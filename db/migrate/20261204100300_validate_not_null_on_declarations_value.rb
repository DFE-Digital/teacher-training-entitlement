class ValidateNotNullOnDeclarationsValue < ActiveRecord::Migration[8.1]
  # Validating the check constraint does not block writes, and with it in place
  # Postgres can set NOT NULL without scanning the table again.
  def up
    validate_check_constraint :declarations, name: "declarations_value_null"
    change_column_null :declarations, :value, false
    remove_check_constraint :declarations, name: "declarations_value_null"
  end

  def down
    add_check_constraint :declarations, "value IS NOT NULL", name: "declarations_value_null", validate: false
    change_column_null :declarations, :value, true
  end
end
