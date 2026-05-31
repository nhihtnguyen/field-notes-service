module Api
  class ArticlesController < ApplicationController
    # GET /api/articles
    # List for the Articles screen — lightweight, no claims.
    def index
      articles = Article.includes(:document).order(updated_at: :desc)
      render json: articles.map { |a| list_item(a) }
    end

    # GET /api/articles/:id
    # Full GenerateResponse: { article, notes, claims } matching the data.js contract.
    def show
      article  = Article.includes(:document, :claims).find(params[:id])
      document = article.document

      paragraphs = DocxParser.paragraphs_from_raw_text(document.raw_text.to_s)
      all_claims = article.claims.order(:id).to_a

      render json: build_response(article, document, paragraphs, all_claims)
    rescue ActiveRecord::RecordNotFound
      render_error("Article not found", :not_found)
    end

    # PATCH /api/articles/:id
    # Field-level update from the editor. Body: { article: { field: value, … } }
    def update
      article = Article.find(params[:id])

      allowed = article_params.to_h
      # ethics comes in as { body: "…" }; store as 1-element array per §8 DB shape
      if allowed.key?("ethics")
        ethics = allowed.delete("ethics")
        allowed["ethics_safety_notes"] = [ethics.slice("body")]
      end

      article.update!(allowed)
      render json: { ok: true, updated_at: article.updated_at }
    rescue ActiveRecord::RecordNotFound
      render_error("Article not found", :not_found)
    rescue ActiveRecord::RecordInvalid => e
      render_error(e.message, :unprocessable_entity)
    end

    # POST /api/articles/:id/regenerate
    # Clears the current generation and re-enqueues the job.
    def regenerate
      article  = Article.find(params[:id])
      document = article.document

      article.claims.destroy_all
      article.update!(
        error_message:        nil,
        raw_llm_response:     nil,
        original_llm_content: nil,
        sections:             [],
        intro_body:           nil,
        intro_claims:         [],
        best_for:             [],
        not_for:              [],
        ethics_safety_notes:  [],
        key_facts:            [],
        faqs:                 [],
        uncertain_claims:     []
      )
      document.update!(status: "generating", error_message: nil)

      job = article.generation_jobs.create!(status: "queued")
      GenerateArticleJob.perform_later(article.id)

      render json: { job_id: job.id }, status: :accepted
    rescue ActiveRecord::RecordNotFound
      render_error("Article not found", :not_found)
    end

    private

    # ── Serialisation ────────────────────────────────────────────────────────

    def build_response(article, document, paragraphs, all_claims)
      claims_by_ref = all_claims.group_by(&:field_ref)

      claims_map = build_claims_map(all_claims, paragraphs)
      notes_map  = build_notes_map(claims_map, paragraphs, document.filename)
      article_shape = build_article(article, claims_by_ref)

      { article: article_shape, notes: notes_map, claims: claims_map }
    end

    # data.js Claim: { n, src, conf ("none" for unsupported), quote }
    def build_claims_map(all_claims, paragraphs)
      all_claims.each_with_index.each_with_object({}) do |(claim, i), map|
        map["c#{claim.id}"] = {
          n:     i + 1,
          src:   note_id_for(claim, paragraphs),
          conf:  claim.confidence == "unsupported" ? "none" : claim.confidence,
          quote: claim.claim_text
        }
      end
    end

    # Only include paragraphs actually referenced by a claim — avoids dumping the full 200-para doc.
    def build_notes_map(claims_map, paragraphs, filename)
      referenced = claims_map.values.filter_map { _1[:src] }.uniq
      paragraphs
        .select { |p| referenced.include?(p[:id]) }
        .each_with_object({}) do |p, map|
          map[p[:id]] = { file: filename, loc: p[:loc], text: p[:text] }
        end
    end

    def build_article(article, claims_by_ref)
      {
        kicker:          article.kicker,
        title:           article.title,
        subtitle:        article.subtitle,
        hero:            article.hero,
        seoTitle:        article.seo_title,
        metaDescription: article.meta_description,
        intro:           {
          body:   article.intro_body,
          claims: claim_ids_for(claims_by_ref, "intro")
        },
        groups:          build_groups(article.sections, claims_by_ref),
        bestFor:         article.best_for,
        notFor:          article.not_for,
        ethics:          {
          body:   article.ethics_safety_notes&.first&.dig("body"),
          claims: claim_ids_for(claims_by_ref, "ethics")
        },
        keyFacts:        build_key_facts(article.key_facts, claims_by_ref),
        faqs:            article.faqs,
        uncertainClaims: article.uncertain_claims,
        status:          article.status,
        flagCount:       claims_by_ref.values.flatten.count { |c| c.confidence != "high" }
      }
    end

    # Inject claim IDs back into the sections JSONB (which was stored without them).
    def build_groups(sections_jsonb, claims_by_ref)
      (sections_jsonb || []).each_with_index.map do |group, gi|
        sections = (group["sections"] || []).each_with_index.map do |section, si|
          section
            .merge("claims" => claim_ids_for(claims_by_ref, "groups.#{gi}.sections.#{si}"))
            .then { |s| s.key?("image_placeholder") ? s.merge("image" => s.delete("image_placeholder")) : s }
        end
        { "name" => group["name"], "sections" => sections }
      end
    end

    def build_key_facts(key_facts, claims_by_ref)
      (key_facts || []).each_with_index.map do |fact, i|
        claim_id = claims_by_ref["key_facts.#{i}"]&.first&.then { "c#{_1.id}" }
        claim_id ? fact.merge("claim" => claim_id) : fact
      end
    end

    def claim_ids_for(claims_by_ref, field_ref)
      (claims_by_ref[field_ref] || []).map { "c#{_1.id}" }
    end

    # Find the paragraph whose offset range contains the claim's source_offset_start.
    def note_id_for(claim, paragraphs)
      return nil unless claim.source_offset_start

      para = paragraphs.find do |p|
        claim.source_offset_start.between?(p[:offset_start], p[:offset_end])
      end
      para&.dig(:id)
    end

    # ── List item ────────────────────────────────────────────────────────────

    def list_item(article)
      {
        id:          article.id,
        title:       article.title.presence || "(untitled)",
        status:      article.status,
        statusLabel: status_label(article.status),
        updated:     article.updated_at.strftime("%B %-d, %Y"),
        meta:        article.document&.filename
      }
    end

    STATUS_LABELS = { "draft" => "Draft", "review" => "In review", "published" => "Published" }.freeze

    def status_label(status)
      STATUS_LABELS.fetch(status, status.capitalize)
    end

    # ── Params ───────────────────────────────────────────────────────────────

    # Whitelist editable fields. JSONB arrays use permit! on the nested hashes
    # since their internal shapes vary and are safe (internal tool, no user-facing input).
    def article_params
      base = params.require(:article).permit(
        :kicker, :title, :subtitle, :hero, :seo_title, :meta_description,
        :intro_body, :status
      ).to_h

      # JSONB fields — permit the whole structure
      %w[sections best_for not_for key_facts faqs ethics uncertain_claims].each do |field|
        base[field] = params[:article][field] if params[:article].key?(field)
      end

      base
    end

    def render_error(message, status)
      render json: { error: message }, status:
    end
  end
end
