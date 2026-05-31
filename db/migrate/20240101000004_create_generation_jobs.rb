class CreateGenerationJobs < ActiveRecord::Migration[8.1]
  def change
    create_table :generation_jobs do |t|
      t.references :article, null: false, foreign_key: true, index: true

      # queued | running | done | failed
      t.string  :status,         null: false, default: "queued"
      t.string  :error_kind
      t.string  :model
      t.string  :prompt_version

      t.jsonb   :token_usage

      t.datetime :started_at
      t.datetime :finished_at

      t.timestamps
    end
  end
end
