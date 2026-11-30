class DropInstutionableIndex < ActiveRecord::Migration[8.1]
  disable_ddl_transaction!

  def change
    remove_index :institutions, %i[institutionable_type institutionable fb_id]
  end
end
