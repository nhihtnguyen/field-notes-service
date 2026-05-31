# Deterministic pre-LLM filter that classifies paragraphs into three visibility buckets:
#
#   public_safe   — safe to publish; passes through to the LLM input
#   internal_only — staff/operator content; stripped from LLM input, kept in raw_text for audit
#   needs_review  — sensitive/charged; passed to the LLM but prompt instructs it to route
#                   these to uncertain_claims so a human must clear them before publishing
#
# This runs inside GenerateArticleJob, AFTER DocxParser, BEFORE the LLM call.
# It never modifies raw_text — provenance offsets stay valid.
class InternalContentFilter
  # Section headings that mark everything below them as internal until the next
  # plausible content section begins (tracked via state machine in #classify).
  INTERNAL_HEADING_PATTERNS = [
    /\ACONTENT WATERFALL/i,
    /\AFor SS to improve/i,
    /\ARecommendations for the operator/i,
    /\AFor the operator/i,
    /\AArticle to write/i,
  ].freeze

  # Individual paragraphs that are always internal regardless of surrounding section.
  ALWAYS_INTERNAL_PATTERNS = [
    /\bresponds? (slowly|late|poorly)\b/i,   # operator gossip
    /\bhow do they ensure quality\b/i,       # operator-scrutiny question (§5a)
    /\Afor other klotoks? is it/i,           # author's own uncertainty (§5a)
  ].freeze

  # Sensitive/charged content. NOT stripped — passed to LLM with routing instructions.
  NEEDS_REVIEW_PATTERNS = [
    /palm.?oil/i,
    /land\s+disput/i,
    /ethnic[- ]*conflict/i,
    /\bkilling\b/i,
    /\bhijab\b/i,
    /\bharass/i,
    /\blocal\s+politics?\b/i,
  ].freeze

  Result = Data.define(:filtered_paragraphs, :classified_paragraphs)

  def self.filter(paragraphs) = new(paragraphs).filter

  def initialize(paragraphs)
    @paragraphs = paragraphs
  end

  # Returns a Result where:
  #   filtered_paragraphs — public_safe + needs_review; these go to the LLM
  #   classified_paragraphs — all paragraphs annotated with :visibility
  def filter
    classified = classify
    Result.new(
      filtered_paragraphs: classified.reject { _1[:visibility] == "internal_only" },
      classified_paragraphs: classified
    )
  end

  private

  def classify
    in_internal_section = false

    @paragraphs.map do |para|
      text = para[:text]

      if internal_heading?(text)
        in_internal_section = true
        para.merge(visibility: "internal_only")
      elsif in_internal_section && exits_section?(text)
        in_internal_section = false
        classify_single(para)
      elsif in_internal_section
        para.merge(visibility: "internal_only")
      else
        classify_single(para)
      end
    end
  end

  def classify_single(para)
    text = para[:text]
    if always_internal?(text)
      para.merge(visibility: "internal_only")
    elsif sensitive?(text)
      para.merge(visibility: "needs_review")
    else
      para.merge(visibility: "public_safe")
    end
  end

  def internal_heading?(text) = INTERNAL_HEADING_PATTERNS.any? { text.match?(_1) }
  def always_internal?(text)  = ALWAYS_INTERNAL_PATTERNS.any? { text.match?(_1) }
  def sensitive?(text)        = NEEDS_REVIEW_PATTERNS.any? { text.match?(_1) }

  # Heuristic exit: a paragraph re-enters public content when it is long enough to
  # be a trip-report sentence (>= 80 chars), starts with a capital, and has no list
  # prefix. Short notes, bullets, and one-liners are treated as continuations of the
  # internal section. 80 chars is intentionally conservative — false negatives
  # (leaving a stray internal line in) are caught by the LLM prompt; false positives
  # (stripping real content) are unrecoverable.
  def exits_section?(text)
    text.length >= 80 &&
      text.match?(/\A[A-Z]/) &&
      !text.match?(/\A[-*•]/) &&
      !text.match?(/\A\d+[.)]\s/)
  end
end
