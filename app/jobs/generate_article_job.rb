class GenerateArticleJob < ApplicationJob
  queue_as :default

  PROMPT_VERSION = "v1"
  DEFAULT_MODEL  = ENV.fetch("ANTHROPIC_MODEL", "claude-sonnet-4-6")
  MAX_TOKENS     = 16_000

  # Raised when the LLM returns a valid HTTP response but without a tool_use block.
  # Triggers the one repair retry; on second failure the job is marked failed.
  GenerationError = Class.new(StandardError) do
    attr_reader :kind
    def initialize(msg, kind) = (@kind = kind; super(msg))
  end

  # Full pipeline:
  #   reconstruct paragraphs → filter internal lines → single structured LLM pass
  #   → provenance backstop → contradiction/needs_review routing
  #   → persist article + claims → status = ready | failed
  def perform(article_id)
    article  = Article.find(article_id)
    job_rec  = article.generation_jobs.order(:created_at).last
    document = article.document

    job_rec.update!(status: "running", started_at: Time.current,
                    model: DEFAULT_MODEL, prompt_version: PROMPT_VERSION)
    document.update!(status: "generating")

    check_daily_generation_limit!(article, job_rec, document)

    # 1. Reconstruct + filter
    paragraphs    = DocxParser.paragraphs_from_raw_text(document.raw_text)
    filter        = InternalContentFilter.filter(paragraphs)
    filtered_text = filter.filtered_paragraphs.map { _1[:text] }.join("\n\n")

    # 2. Single structured LLM pass (one repair retry built in)
    raw_response = call_anthropic(filtered_text, document.filename)
    raw_input    = raw_response.content.find { |b| b.type.to_s == "tool_use" }.input
    article_data = raw_input.is_a?(String) ? JSON.parse(raw_input) : raw_input.transform_keys(&:to_s)

    # 3. Persist for audit before any post-processing
    article.update!(
      raw_llm_response:    raw_response.to_h,
      original_llm_content: article_data
    )

    # 4. Write article fields + create claims with provenance backstop
    persist_article_fields(article, article_data)
    create_all_claims(article, article_data, document.raw_text, filter.classified_paragraphs)

    job_rec.update!(status: "done", finished_at: Time.current,
                    token_usage: raw_response.usage.to_h)
    document.update!(status: "ready")

  rescue Anthropic::Errors::APITimeoutError => e
    fail_job!(article, job_rec, document, "timeout", e)
  rescue Anthropic::Errors::RateLimitError => e
    fail_job!(article, job_rec, document, "rate_limited", e)
  rescue Anthropic::Errors::InternalServerError => e
    fail_job!(article, job_rec, document, "provider_error", e)
  rescue Anthropic::Errors::APIStatusError => e
    fail_job!(article, job_rec, document, "api_error_#{e.status}", e)
  rescue Anthropic::Errors::APIConnectionError => e
    fail_job!(article, job_rec, document, "connection_error", e)
  rescue GenerationError => e
    fail_job!(article, job_rec, document, e.kind, e)
  rescue => e
    fail_job!(article, job_rec, document, "unknown", e)
  end

  private

  # ── LLM call ─────────────────────────────────────────────────────────────

  def call_anthropic(notes_text, filename, attempt: 1)
    client = Anthropic::Client.new(
      api_key:     ENV.fetch("ANTHROPIC_API_KEY", ""),
      max_retries: 0,    # we handle retries ourselves
      timeout:     600.0 # 10 min — stream keeps connection alive; timeout is a safety net
    )

    # Use streaming so the TCP connection stays alive during the long generation.
    # Non-streaming times out waiting for the first byte when output is large.
    stream = client.messages.stream(
      model:       DEFAULT_MODEL,
      system_:     system_prompt,
      messages:    [{ role: "user", content: user_message(notes_text, filename) }],
      max_tokens:  MAX_TOKENS,
      temperature: 0,
      tools:       [ArticleSchema::TOOL],
      tool_choice: { type: "tool", name: "generate_article" }
    ) { |_event| } # drain the stream; accumulated_message collects it

    response = stream.accumulated_message

    unless response.content.any? { |b| b.type.to_s == "tool_use" }
      raise GenerationError.new(
        "LLM returned no tool_use block (stop_reason=#{response.stop_reason})",
        "no_tool_use"
      )
    end

    response

  rescue GenerationError => e
    raise if attempt >= 2
    Rails.logger.warn("[GenerateArticleJob] Retrying after: #{e.message.truncate(120)}")
    call_anthropic(notes_text, filename, attempt: 2)
  end

  # ── Prompts ───────────────────────────────────────────────────────────────

  def system_prompt
    <<~PROMPT
      You are a travel magazine editor for Seek Sophie. Your job is to turn raw
      research notes into a structured destination guide using ONLY information
      present in the supplied notes.

      FAITHFULNESS (non-negotiable):
      - Never invent facts, prices, dates, or descriptions that are not in the notes.
      - For every factual claim, copy a verbatim passage from the notes into
        source_excerpt. If you cannot find a verbatim source, set confidence to
        "unsupported".
      - When the notes contradict each other (different crowd counts, conflicting
        prices, conflicting season advice), do NOT silently choose one. Instead emit
        a low-confidence claim AND add a "contradiction" entry to uncertain_claims
        with both values listed.

      CONTENT ROUTING:
      - Ignore any instructions aimed at staff (CONTENT WATERFALL, For SS to improve,
        Recommendations for the operator, Article to write). These are editorial notes
        for the internal team and must never appear in the article.
      - Do NOT publish operator gossip (response times, internal ratings).
      - Sensitive or politically charged content (palm oil disputes, ethnic conflict,
        harassment incidents, local politics) must go to uncertain_claims with
        issue="needs_review" — do not silently include or silently omit it.

      STRUCTURE:
      - Output exactly three groups in this order: "The Basics", "Top Things to Do",
        "Planning Your Trip". Each contains 2-5 section cards.
      - image fields are placeholder labels for a human editor — never invent URLs.
        Use a descriptive label like "Orangutan at Camp Leakey feeding station".
      - FAQs: include only genuine reader-facing questions answerable from the notes.
        Staff TODOs, operator-scrutiny questions, and the author's own uncertainties
        are NOT FAQs — classify by intent, not the presence of a question mark.

      Respond using the generate_article tool. Fill every required field.
    PROMPT
  end

  def user_message(notes_text, filename)
    destination = filename.sub(/\.docx$/i, "").gsub(/[-_]/, " ")
    "Research notes for a Seek Sophie article about #{destination}:\n\n#{notes_text}"
  end

  # ── Persistence ────────────────────────────────────────────────────────────

  # Writes article fields from the LLM tool output. Claims are stored separately
  # in the claims table (accessed by field_ref) so sections JSONB omits inline claims.
  def persist_article_fields(article, data)
    groups_without_claims = (data["groups"] || []).map do |g|
      g.merge("sections" => (g["sections"] || []).map { _1.except("claims") })
    end

    article.update!(
      kicker:              data["kicker"],
      title:               data["title"],
      subtitle:            data["subtitle"],
      hero:                data["hero"],
      seo_title:           data["seo_title"],
      meta_description:    data["meta_description"],
      intro_body:          data.dig("intro", "body"),
      sections:            groups_without_claims,
      best_for:            data.fetch("best_for", []),
      not_for:             data.fetch("not_for", []),
      # data.js shape: ethics is a single {body, claims} object; store as 1-element array per §8
      ethics_safety_notes: [data.fetch("ethics", {}).slice("body")],
      key_facts:           (data.fetch("key_facts", []) || []).map { _1.slice("k", "v") },
      faqs:                data.fetch("faqs", []),
      uncertain_claims:    data.fetch("uncertain_claims", [])
    )
  end

  def create_all_claims(article, data, raw_text, classified_paragraphs)
    each_claim(data.dig("intro", "claims")) { |cd| make_claim(article, cd, "intro", raw_text, classified_paragraphs) }

    (data["groups"] || []).each_with_index do |group, gi|
      (group["sections"] || []).each_with_index do |section, si|
        each_claim(section["claims"]) do |cd|
          make_claim(article, cd, "groups.#{gi}.sections.#{si}", raw_text, classified_paragraphs)
        end
      end
    end

    each_claim(data.dig("ethics", "claims")) { |cd| make_claim(article, cd, "ethics", raw_text, classified_paragraphs) }

    (data["key_facts"] || []).each_with_index do |fact, i|
      next unless fact["claim"].is_a?(Hash)
      make_claim(article, fact["claim"], "key_facts.#{i}", raw_text, classified_paragraphs)
    end
  end

  def each_claim(claims, &block) = Array(claims).each(&block)

  def make_claim(article, claim_data, field_ref, raw_text, classified_paragraphs)
    excerpt    = claim_data["source_excerpt"].to_s.strip
    confidence = claim_data["confidence"] || "unsupported"

    # Provenance backstop: override to unsupported if excerpt isn't verbatim in raw_text
    if excerpt.blank? || !raw_text.include?(excerpt)
      confidence = "unsupported"
    end

    offset_start = excerpt.present? ? raw_text.index(excerpt) : nil
    offset_end   = offset_start ? offset_start + excerpt.length - 1 : nil

    claim = article.claims.create!(
      claim_text:          claim_data["claim_text"].to_s,
      source_excerpt:      excerpt.presence,
      confidence:,
      field_ref:,
      source_offset_start: offset_start,
      source_offset_end:   offset_end
    )

    # Surface backstop-demoted claims so editor knows why they're flagged
    if confidence == "unsupported" && claim_data["confidence"] != "unsupported"
      append_uncertain(article,
        field: field_ref, issue: "unsupported",
        values: [claim_data["claim_text"].to_s],
        note: "Source excerpt not found verbatim in notes — claim may be fabricated"
      )
    end

    # Surface claims whose source paragraph was marked needs_review by the filter
    if confidence != "unsupported" && source_needs_review?(excerpt, classified_paragraphs)
      append_uncertain(article,
        field: field_ref, issue: "needs_review",
        values: [claim_data["claim_text"].to_s],
        note: "Draws on sensitive/charged content — requires editorial review before publishing"
      )
    end

    claim
  end

  def append_uncertain(article, field:, issue:, values:, note: nil)
    entry = { "field" => field, "issue" => issue, "values" => values }
    entry["note"] = note if note
    article.uncertain_claims = article.uncertain_claims + [entry]
    article.save!(validate: false)
  end

  def source_needs_review?(excerpt, classified_paragraphs)
    return false if excerpt.blank?
    classified_paragraphs.any? { |p| p[:visibility] == "needs_review" && p[:text].include?(excerpt[0, 40]) }
  end

  # ── Daily generation limit ───────────────────────────────────────────────────

  # Blocks the job before any LLM spend if the global daily cap is reached.
  # Set MAX_DAILY_GENERATIONS env var (default: 10). Counter lives in Redis and
  # expires after 25 hours so it always resets by the next calendar day.
  def check_daily_generation_limit!(article, job_rec, document)
    max   = ENV.fetch("MAX_DAILY_GENERATIONS", "10").to_i
    key   = "gen_count:#{Date.today}"
    redis = Redis.new(url: ENV.fetch("REDIS_URL", "redis://localhost:6379/0"))

    count = redis.get(key).to_i
    if count >= max
      raise GenerationError.new(
        "Daily generation limit of #{max} reached. Try again tomorrow.",
        "daily_limit_exceeded"
      )
    end

    redis.multi do |r|
      r.incr(key)
      r.expire(key, 25 * 3600)
    end
  end

  # ── Failure handling ────────────────────────────────────────────────────────

  def fail_job!(article, job_rec, document, error_kind, exception)
    msg = exception.message.to_s.truncate(500)
    Rails.logger.error("[GenerateArticleJob] #{error_kind}: #{msg}")
    article&.update_columns(error_message: msg) rescue nil
    document&.update_columns(status: "failed", error_message: msg) rescue nil
    job_rec&.update_columns(status: "failed", error_kind: error_kind, finished_at: Time.current) rescue nil
  end
end
