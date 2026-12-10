class AddNotNullCheckToDeclarationsValue < ActiveRecord::Migration[8.1]
  # NOT VALID check constraint first, so existing rows are not scanned while the table is locked.
  def change
    change_column_default :declarations, :value, from: nil, to: 0
    add_check_constraint :declarations, "value IS NOT NULL", name: "declarations_value_null", validate: false
  end
end
