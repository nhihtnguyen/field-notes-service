module Api
  class DocumentsController < ApplicationController
    MAX_FILE_SIZE = 10.megabytes

    # POST /api/documents
    # Validates, parses docx, creates Document + Article + GenerationJob.
    # Returns IDs immediately; frontend polls /api/generation_jobs/:job_id.
    def create
      file = params[:file]

      return render_error("No file uploaded", :unprocessable_entity)                               if file.blank?
      return render_error("Only .docx files are accepted", :unprocessable_entity)                  unless docx_extension?(file)
      return render_error("File too large — maximum is 10 MB", :unprocessable_entity)              if file.size > MAX_FILE_SIZE

      parsed   = DocxParser.parse(file.tempfile.path)
      document = Document.create!(filename: file.original_filename, raw_text: parsed.raw_text, status: "extracted")
      document.file.attach(file)

      article = document.create_article!(status: "draft")
      job     = article.generation_jobs.create!(status: "queued")
      GenerateArticleJob.perform_later(article.id)

      render json: { document_id: document.id, article_id: article.id, job_id: job.id }, status: :created

    rescue DocxParser::PasswordProtectedError, DocxParser::ParseError => e
      render_error(e.message, :unprocessable_entity)
    rescue DocxParser::EmptyDocumentError => e
      render_error(e.message, :unprocessable_entity)
    end

    # GET /api/documents/:id
    def show
      render json: serialize(Document.find(params[:id]))
    rescue ActiveRecord::RecordNotFound
      render_error("Document not found", :not_found)
    end

    # GET /api/documents/:id/status
    def status
      document = Document.find(params[:id])
      render json: { status: document.status, error_message: document.error_message }
    rescue ActiveRecord::RecordNotFound
      render_error("Document not found", :not_found)
    end

    private

    def docx_extension?(file)
      File.extname(file.original_filename).casecmp?(".docx")
    end

    def render_error(message, status)
      render json: { error: message }, status:
    end

    def serialize(doc)
      {
        id:            doc.id,
        filename:      doc.filename,
        status:        doc.status,
        error_message: doc.error_message,
        created_at:    doc.created_at,
        updated_at:    doc.updated_at
      }
    end
  end
end
