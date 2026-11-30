class DropInstutionableIndex < ActiveRecord::Migration[8.1]
  disable_ddl_transaction!

  def change
    remove_index :institutions, %i[institutionable_type institutionable_id], algorithm: :concurrently, if_exists: true
  end
end
