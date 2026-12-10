class CreateTrnRequests < ActiveRecord::Migration[8.1]
  def change
    create_table :trn_requests do |t|
      t.references :teacher, null: false, foreign_key: true, index: { unique: true }
      t.string :one_login_subject, null: false
      t.text :refresh_token
      t.datetime :refresh_token_updated_at
      t.datetime :activation_requested_at
      t.datetime :completed_at

      t.timestamps
    end

    add_index :trn_requests, :one_login_subject, unique: true
    add_index :trn_requests, :refresh_token_updated_at
  end
end
