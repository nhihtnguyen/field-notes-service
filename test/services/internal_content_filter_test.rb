require "test_helper"

class InternalContentFilterTest < ActiveSupport::TestCase
  # ── §5 internal_only stripping ────────────────────────────────────────────

  test "For SS to improve heading is internal_only" do
    result = filter([{ id: "n1", text: "For SS to improve:" }])
    assert_equal "internal_only", visibility(result, "n1")
  end

  test "bullet under For SS to improve is internal_only (section tracking)" do
    result = filter([
      { id: "n1", text: "For SS to improve:" },
      { id: "n2", text: "- Add better photos to the website" }
    ])
    assert_equal "internal_only", visibility(result, "n1")
    assert_equal "internal_only", visibility(result, "n2")
  end

  test "For SS to improve content never reaches filtered_paragraphs" do
    result = filter([
      { id: "n1", text: "For SS to improve:" },
      { id: "n2", text: "- Improve the booking page layout significantly" }
    ])
    assert_empty result.filtered_paragraphs
  end

  test "CONTENT WATERFALL staff question is internal_only" do
    result = filter([{ id: "n1", text: "CONTENT WATERFALL: Is Orangutan Tourism ethical?" }])
    assert_equal "internal_only", visibility(result, "n1")
  end

  test "CONTENT WATERFALL question never reaches filtered_paragraphs" do
    result = filter([{ id: "n1", text: "CONTENT WATERFALL: Is Orangutan Tourism ethical?" }])
    assert_empty result.filtered_paragraphs
  end

  test "operator gossip (responds slowly) is always internal_only" do
    result = filter([{ id: "n1", text: "One operator responds slowly to enquiries and has inconsistent guides." }])
    assert_equal "internal_only", visibility(result, "n1")
  end

  test "how do they ensure quality question is internal_only (§5a)" do
    result = filter([{ id: "n1", text: "how do they ensure quality and consistency?" }])
    assert_equal "internal_only", visibility(result, "n1")
  end

  # ── §5a FAQ split ─────────────────────────────────────────────────────────

  test "reader question (Are the hikes hard?) is public_safe" do
    result = filter([{ id: "n1", text: "Are the hikes hard? Most visitors manage the Padar steps in 30-45 minutes." }])
    assert_equal "public_safe", visibility(result, "n1")
  end

  test "reader question passes through to filtered_paragraphs" do
    result = filter([{ id: "n1", text: "Are the hikes hard? Most visitors manage the Padar steps in 30-45 minutes." }])
    assert_equal 1, result.filtered_paragraphs.length
  end

  # ── needs_review ──────────────────────────────────────────────────────────

  test "palm oil content is needs_review" do
    result = filter([{ id: "n1", text: "The palm oil industry has caused significant land disputes in the region." }])
    assert_equal "needs_review", visibility(result, "n1")
  end

  test "needs_review paragraphs pass through to filtered_paragraphs (LLM routes them)" do
    result = filter([{ id: "n1", text: "The palm oil industry has caused significant land disputes in the region." }])
    assert_equal 1, result.filtered_paragraphs.length
    assert_equal "needs_review", result.filtered_paragraphs.first[:visibility]
  end

  test "hijab content is needs_review" do
    result = filter([{ id: "n1", text: "A guide reported being harassed about her hijab at the port." }])
    assert_equal "needs_review", visibility(result, "n1")
  end

  # ── public_safe passthrough ───────────────────────────────────────────────

  test "normal trip content is public_safe" do
    result = filter([{ id: "n1", text: "Bring bug spray — the forest is dense and insects are active at dawn and dusk." }])
    assert_equal "public_safe", visibility(result, "n1")
  end

  private

  def filter(paras) = InternalContentFilter.filter(paras)

  def visibility(result, id)
    result.classified_paragraphs.find { _1[:id] == id }&.dig(:visibility)
  end
end
