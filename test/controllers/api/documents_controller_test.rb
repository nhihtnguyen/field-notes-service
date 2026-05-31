require "test_helper"

class Api::DocumentsControllerTest < ActionDispatch::IntegrationTest
  setup do
    @valid_docx = build_docx(["Fly into Labuan Bajo — everything happens from the harbour."])
    @empty_docx = build_docx([])
    @corrupt    = Tempfile.new(["corrupt", ".docx"]).tap { |f| f.write("not a zip"); f.close }.path
  end

  teardown do
    [@valid_docx, @empty_docx, @corrupt].each { |p| File.unlink(p) rescue nil }
  end

  # ── happy path ─────────────────────────────────────────────────────────────

  test "accepts valid .docx and returns document/article/job IDs" do
    post api_documents_path, params: { file: upload(@valid_docx, "notes.docx") }
    assert_response :created
    json = JSON.parse(response.body)
    assert json.key?("document_id"), "missing document_id"
    assert json.key?("article_id"),  "missing article_id"
    assert json.key?("job_id"),      "missing job_id"
  end

  test "persists raw_text on the document record" do
    post api_documents_path, params: { file: upload(@valid_docx, "notes.docx") }
    assert_response :created
    doc = Document.find(JSON.parse(response.body)["document_id"])
    assert_not_empty doc.raw_text
    assert doc.raw_text.include?("Labuan Bajo")
  end

  # ── validation gate (§6) ───────────────────────────────────────────────────

  test "rejects request with no file" do
    post api_documents_path
    assert_response :unprocessable_entity
    assert_equal "No file uploaded", error_message
  end

  test "rejects non-.docx extension with specific message" do
    pdf = Tempfile.create(["test", ".pdf"]).tap { |f| f.write("%PDF"); f.rewind }
    post api_documents_path, params: { file: upload(pdf, "test.pdf") }
    assert_response :unprocessable_entity
    assert_match "Only .docx", error_message
  end

  test "rejects oversized file" do
    big = Tempfile.new(["big", ".docx"])
    big.truncate(10.megabytes + 1)  # sparse file — sets size instantly without filling disk
    big.close
    post api_documents_path, params: { file: upload(big.path, "big.docx") }
    assert_response :unprocessable_entity
    assert_match "too large", error_message
  ensure
    big.unlink rescue nil
  end

  test "rejects password-protected or corrupt file with specific message" do
    post api_documents_path, params: { file: upload(@corrupt, "corrupt.docx") }
    assert_response :unprocessable_entity
    assert_match "password-protected", error_message
  end

  test "rejects image-only docx (zero extractable text) with specific message" do
    post api_documents_path, params: { file: upload(@empty_docx, "empty.docx") }
    assert_response :unprocessable_entity
    assert_match "No text", error_message
  end

  private

  # Rack::Test::UploadedFile is what Rails integration tests expect for multipart uploads.
  # ActionDispatch::Http::UploadedFile is what the controller receives AFTER rack parses the request.
  def upload(path, _filename = nil)
    Rack::Test::UploadedFile.new(path, "application/octet-stream", true)
  end

  def error_message
    JSON.parse(response.body)["error"]
  end

  # Returns a path string (not a Tempfile) so File.open gets a plain String.
  def build_docx(texts)
    xml = '<w:document xmlns:w="http://schemas.openxmlformats.org/wordprocessingml/2006/main"><w:body>' +
          texts.map { |t| "<w:p><w:r><w:t>#{CGI.escapeHTML(t)}</w:t></w:r></w:p>" }.join +
          "</w:body></w:document>"
    f = Tempfile.new(["test", ".docx"])
    path = f.path
    f.close  # close before Zip writes to the same path
    Zip::OutputStream.open(path) do |z|
      z.put_next_entry("[Content_Types].xml"); z.write("<Types/>")
      z.put_next_entry("word/document.xml");   z.write(xml)
    end
    path
  end
end
