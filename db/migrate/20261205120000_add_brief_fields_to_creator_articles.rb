# frozen_string_literal: true

class AddBriefFieldsToCreatorArticles < ActiveRecord::Migration[8.0]
  disable_ddl_transaction!

  def change
    # A weekly brief is an article about one field's week, citing several sources. One per field and week.
    add_column :creator_articles, :kind, :string, null: false, default: 'article'
    add_column :creator_articles, :specialty_key, :string
    add_column :creator_articles, :week_of, :date
    add_column :creator_articles, :sources, :jsonb, null: false, default: []
    add_index :creator_articles, [:specialty_key, :week_of], unique: true, where: "kind = 'brief'", algorithm: :concurrently
  end
end
