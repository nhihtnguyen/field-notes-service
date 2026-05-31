class CreateArticles < ActiveRecord::Migration[8.1]
  def change
    create_table :articles do |t|
      t.references :document, null: false, foreign_key: true, index: true
      t.string  :status,        null: false, default: "draft"
      t.string  :article_type,  null: false, default: "destination_guide"

      # SEO / header fields
      t.string :title
      t.string :subtitle
      t.string :kicker
      t.string :seo_title
      t.string :meta_description
      t.string :hero

      t.text   :intro_body
      t.jsonb  :intro_claims,         default: []

      # Structured body — ordered cards grouped by section
      # Shape: [{ name:, sections: [{ heading:, body:, claims:[], image: }] }]
      t.jsonb  :sections,             default: []

      t.jsonb  :best_for,             default: []
      t.jsonb  :not_for,              default: []

      # ethics_safety_notes is an array per CLAUDE.md §8; MVP renders index 0.
      # Shape: [{ body:, claims: [] }]
      t.jsonb  :ethics_safety_notes,  default: []

      t.jsonb  :key_facts,            default: []
        # Shape: [{ k:, v:, claim: }]

      t.jsonb  :faqs,                 default: []
        # Shape: [{ q:, a: }]

      t.jsonb  :uncertain_claims,     default: []
        # Contradictions + needs_review items land here for editor review

      t.jsonb  :raw_llm_response
      t.jsonb  :original_llm_content

      t.string :error_message

      t.timestamps
    end

    add_index :articles, :status
  end
end
