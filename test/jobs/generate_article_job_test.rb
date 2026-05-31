require "test_helper"
# minitest/mock (stub) is absent from minitest 6.x; we use ActiveSupport::Testing::ConstantStubbing
# (stub_const) instead, which is included in ActiveSupport::TestCase automatically.

class GenerateArticleJobTest < ActiveSupport::TestCase
  # Raw text that matches the source_excerpts in VALID_ARTICLE_DATA below.
  RAW_TEXT = "Fly into the gateway airport by connecting flight.\n\nDry season April to December is the best time."

  VALID_ARTICLE_DATA = {
    "kicker"           => "Field Notes · Test",
    "title"            => "Test Destination",
    "subtitle"         => "A wonderful place.",
    "hero"             => "Hero image placeholder",
    "seo_title"        => "Test Destination Guide",
    "meta_description" => "A comprehensive guide under 160 chars.",
    "intro" => {
      "body"   => "An amazing destination worth visiting.",
      "claims" => [
        { "claim_text" => "Fly in by air", "source_excerpt" => "Fly into the gateway airport by connecting flight.", "confidence" => "high" }
      ]
    },
    "groups" => [
      {
        "name"     => "The Basics",
        "sections" => [
          {
            "heading" => "Getting There",
            "body"    => "Fly in.",
            "claims"  => [
              { "claim_text" => "Gateway airport", "source_excerpt" => "Fly into the gateway airport by connecting flight.", "confidence" => "high" }
            ]
          }
        ]
      },
      { "name" => "Top Things to Do",    "sections" => [{ "heading" => "Wildlife", "body" => "See the wildlife.", "claims" => [] }] },
      { "name" => "Planning Your Trip",  "sections" => [{ "heading" => "Costs",   "body" => "Budget carefully.", "claims" => [] }] }
    ],
    "best_for"         => ["Wildlife lovers"],
    "not_for"          => ["Luxury travellers"],
    "ethics"           => { "body" => "Tread lightly.", "claims" => [] },
    "key_facts"        => [{ "k" => "Season", "v" => "Dry season" }],
    "faqs"             => [{ "q" => "Is it safe?", "a" => "Yes." }],
    "uncertain_claims" => []
  }.freeze

  setup do
    @document = create(:document, raw_text: RAW_TEXT)
    @article  = create(:article, document: @document)
    @job_rec  = create(:generation_job, article: @article)
  end

  # ── valid response persisted ───────────────────────────────────────────────

  test "valid LLM response persists article fields and claims" do
    with_mock_llm(VALID_ARTICLE_DATA) do
      GenerateArticleJob.new.perform(@article.id)
    end

    @article.reload
    @document.reload
    @job_rec.reload

    assert_equal "Test Destination", @article.title
    assert_equal "Field Notes · Test", @article.kicker
    assert_equal "ready", @document.status
    assert_equal "done",  @job_rec.status
    assert_operator @article.claims.count, :>, 0
  end

  test "claims are created with correct confidence" do
    with_mock_llm(VALID_ARTICLE_DATA) do
      GenerateArticleJob.new.perform(@article.id)
    end

    intro_claim = @article.claims.find_by(field_ref: "intro")
    assert_not_nil intro_claim
    assert_equal "high", intro_claim.confidence
    assert_not_nil intro_claim.source_offset_start
  end

  test "raw_llm_response and original_llm_content are stored for audit" do
    with_mock_llm(VALID_ARTICLE_DATA) do
      GenerateArticleJob.new.perform(@article.id)
    end
    @article.reload
    assert_not_nil @article.raw_llm_response
    assert_not_nil @article.original_llm_content
  end

  # ── provenance backstop ────────────────────────────────────────────────────

  test "claim with source_excerpt absent from raw_text is flagged unsupported" do
    fabricated_data = deep_merge(VALID_ARTICLE_DATA, "intro" => {
      "claims" => [{ "claim_text" => "Fabricated claim", "source_excerpt" => "THIS DOES NOT EXIST IN THE NOTES", "confidence" => "high" }]
    })

    with_mock_llm(fabricated_data) do
      GenerateArticleJob.new.perform(@article.id)
    end

    claim = @article.claims.find_by(field_ref: "intro")
    assert_equal "unsupported", claim.confidence
  end

  test "backstop-demoted claim is added to uncertain_claims" do
    fabricated_data = deep_merge(VALID_ARTICLE_DATA, "intro" => {
      "claims" => [{ "claim_text" => "Invented fact", "source_excerpt" => "COMPLETELY INVENTED SOURCE", "confidence" => "high" }]
    })

    with_mock_llm(fabricated_data) do
      GenerateArticleJob.new.perform(@article.id)
    end

    @article.reload
    issues = @article.uncertain_claims.map { _1["issue"] }
    assert_includes issues, "unsupported"
  end

  # ── contradiction / uncertain_claims routing ───────────────────────────────

  test "LLM-reported contradictions are persisted to uncertain_claims" do
    data_with_contradiction = deep_merge(VALID_ARTICLE_DATA, "uncertain_claims" => [{
      "field"  => "groups.0.sections.0",
      "issue"  => "contradiction",
      "values" => ["6,000 orangutans", "57,000 orangutans"],
      "note"   => "Notes give conflicting population counts"
    }])

    with_mock_llm(data_with_contradiction) do
      GenerateArticleJob.new.perform(@article.id)
    end

    @article.reload
    contradiction = @article.uncertain_claims.find { _1["issue"] == "contradiction" }
    assert_not_nil contradiction
    assert_includes contradiction["values"], "6,000 orangutans"
  end

  # ── repair retry on malformed response ────────────────────────────────────

  test "no tool_use response triggers one retry then marks job failed" do
    empty_response = build_empty_response
    fake_messages  = Class.new { define_method(:create) { |**_| empty_response } }.new
    fake_client    = Class.new do
      define_method(:initialize) { |**_| }
      define_method(:messages)   { fake_messages }
    end

    stub_const(Anthropic, :Client, fake_client) do
      GenerateArticleJob.new.perform(@article.id)
    end

    @job_rec.reload
    @document.reload

    assert_equal "failed",     @job_rec.status
    assert_equal "no_tool_use", @job_rec.error_kind
    assert_equal "failed",     @document.status
  end

  private

  # Replace Anthropic::Client constant for the duration of the block using
  # ActiveSupport::Testing::ConstantStubbing#stub_const (minitest 6 has no stub()).
  def with_mock_llm(article_data)
    response      = build_llm_response(article_data)
    fake_messages = Class.new { define_method(:create) { |**_| response } }.new
    fake_client   = Class.new do
      define_method(:initialize) { |**_| }
      define_method(:messages)   { fake_messages }
    end
    stub_const(Anthropic, :Client, fake_client) { yield }
  end

  # Use anonymous Structs — OpenStruct#to_h conflicts with the attribute name.
  def build_llm_response(article_data)
    tool  = Struct.new(:type, :input).new("tool_use", article_data)
    usage = Struct.new(:input_tokens, :output_tokens).new(100, 200)
    Struct.new(:content, :usage, :stop_reason).new([tool], usage, "tool_use")
  end

  def build_empty_response
    usage = Struct.new(:input_tokens, :output_tokens).new(0, 0)
    Struct.new(:content, :usage, :stop_reason).new([], usage, "end_turn")
  end

  # Shallow-merge top-level keys, replacing nested hashes where specified.
  def deep_merge(base, overrides)
    base.merge(overrides) do |_key, old_val, new_val|
      old_val.is_a?(Hash) && new_val.is_a?(Hash) ? old_val.merge(new_val) : new_val
    end
  end
end
