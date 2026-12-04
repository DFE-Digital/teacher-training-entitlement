class AddLastSignedInAtToAdminUsers < ActiveRecord::Migration[8.1]
  def change
    add_column :admin_users, :last_signed_in_at, :datetime
  end
end
