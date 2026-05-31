require "test_helper"

class DocxParserTest < ActiveSupport::TestCase
  # ── parse ──────────────────────────────────────────────────────────────────

  test "extracts paragraphs with correct text" do
    result = DocxParser.parse(build_docx(["First paragraph", "Second paragraph"]))
    assert_equal 2, result.paragraphs.length
    assert_equal "First paragraph", result.paragraphs[0][:text]
    assert_equal "Second paragraph", result.paragraphs[1][:text]
  end

  test "joins paragraphs with double newline in raw_text" do
    result = DocxParser.parse(build_docx(["Alpha", "Beta"]))
    assert_equal "Alpha\n\nBeta", result.raw_text
  end

  test "filters empty paragraphs" do
    result = DocxParser.parse(build_docx(["Hello", "", "  ", "World"]))
    assert_equal 2, result.paragraphs.length
    assert_equal "Hello\n\nWorld", result.raw_text
  end

  test "offsets are stable: raw_text[offset_start..offset_end] == text" do
    result = DocxParser.parse(build_docx(["First paragraph here", "Second paragraph here", "Third one"]))
    result.paragraphs.each do |p|
      assert_equal p[:text], result.raw_text[p[:offset_start]..p[:offset_end]],
                   "Offset mismatch for #{p[:id]}"
    end
  end

  test "assigns stable ids and loc labels" do
    result = DocxParser.parse(build_docx(["A", "B", "C"]))
    assert_equal %w[n1 n2 n3], result.paragraphs.map { _1[:id] }
    assert_equal ["¶ 1", "¶ 2", "¶ 3"], result.paragraphs.map { _1[:loc] }
  end

  test "raises EmptyDocumentError for image-only doc (no text)" do
    assert_raises(DocxParser::EmptyDocumentError) { DocxParser.parse(build_docx([])) }
  end

  test "raises PasswordProtectedError for non-zip file" do
    path = Tempfile.create(["corrupt", ".docx"]).tap { |f| f.write("not a zip"); f.rewind }.path
    assert_raises(DocxParser::PasswordProtectedError) { DocxParser.parse(path) }
  end

  test "raises ParseError when word/document.xml is missing" do
    path = Tempfile.create(["noxml", ".docx"])
    Zip::OutputStream.open(path) { |z| z.put_next_entry("other.xml"); z.write("<x/>") }
    assert_raises(DocxParser::ParseError) { DocxParser.parse(path) }
  end

  # ── paragraphs_from_raw_text ──────────────────────────────────────────────

  test "paragraphs_from_raw_text round-trips offsets" do
    raw = "First para here.\n\nSecond para here.\n\nThird para."
    paras = DocxParser.paragraphs_from_raw_text(raw)
    paras.each do |p|
      assert_equal p[:text], raw[p[:offset_start]..p[:offset_end]], "Offset mismatch for #{p[:id]}"
    end
  end

  test "paragraphs_from_raw_text assigns sequential ids" do
    paras = DocxParser.paragraphs_from_raw_text("A\n\nB\n\nC")
    assert_equal %w[n1 n2 n3], paras.map { _1[:id] }
  end

  private

  def build_docx(texts)
    xml = '<w:document xmlns:w="http://schemas.openxmlformats.org/wordprocessingml/2006/main"><w:body>' +
          texts.map { |t| "<w:p><w:r><w:t>#{CGI.escapeHTML(t)}</w:t></w:r></w:p>" }.join +
          "</w:body></w:document>"
    path = Tempfile.create(["test", ".docx"])
    Zip::OutputStream.open(path) do |z|
      z.put_next_entry("[Content_Types].xml"); z.write("<Types/>")
      z.put_next_entry("word/document.xml");   z.write(xml)
    end
    path
  end
end
