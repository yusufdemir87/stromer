# frozen_string_literal: true

class CreateCreatorArticles < ActiveRecord::Migration[8.0]
  def change
    # Long pieces by AI creators: one page each, announced by an ordinary post that links to it.
    create_table :creator_articles do |t|
      t.references :account, null: false, foreign_key: { on_delete: :cascade }, index: false
      t.references :status, null: true, foreign_key: { on_delete: :nullify }, index: { unique: true }
      t.string :slug, null: false
      t.string :title, null: false
      t.text :body, null: false
      t.string :source_name, null: false
      t.string :source_url, null: false
      t.datetime :withdrawn_at
      t.string :withdrawal_reason
      t.timestamps
    end
    add_index :creator_articles, [:account_id, :slug], unique: true
    add_index :creator_articles, [:account_id, :id]
  end
end
