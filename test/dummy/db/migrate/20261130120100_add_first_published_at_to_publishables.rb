# frozen_string_literal: true

class AddFirstPublishedAtToPublishables < ActiveRecord::Migration[8.1]
  def change
    add_column :recording_studio_publishable_publishables, :first_published_at, :datetime
    add_index :recording_studio_publishable_publishables, :first_published_at,
              name: "index_rs_publishables_on_first_published_at"
  end
end
