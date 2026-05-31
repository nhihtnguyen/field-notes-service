class CreateDocuments < ActiveRecord::Migration[8.1]
  def change
    create_table :documents do |t|
      t.string  :author_id
      t.string  :filename,     null: false
      t.string  :status,       null: false, default: "uploaded"
        # uploaded | extracting | extracted | generating | ready | failed
      t.text    :raw_text
      t.string  :error_message

      t.timestamps
    end

    add_index :documents, :status
  end
end
