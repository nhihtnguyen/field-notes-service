class CreateClaims < ActiveRecord::Migration[8.1]
  def change
    create_table :claims do |t|
      t.references :article, null: false, foreign_key: true, index: true

      # Which card/field this claim supports (e.g. "sections[2].body", "intro")
      t.string  :field_ref

      t.text    :claim_text
      t.text    :source_excerpt        # verbatim span from raw_text
      t.integer :source_offset_start
      t.integer :source_offset_end

      # high | low | unsupported
      # unsupported = source_excerpt not found in raw_text (backstop catch)
      t.string  :confidence, null: false, default: "high"

      t.timestamps
    end

    add_index :claims, :confidence
  end
end
