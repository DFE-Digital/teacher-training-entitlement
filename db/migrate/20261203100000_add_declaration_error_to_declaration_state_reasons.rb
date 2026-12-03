class AddDeclarationErrorToDeclarationStateReasons < ActiveRecord::Migration[8.1]
  disable_ddl_transaction!

  def up
    safety_assured { execute "ALTER TYPE declaration_state_reasons ADD VALUE IF NOT EXISTS 'declaration_error'" }
  end

  def down
    # Postgres cannot drop a value from an enum type; leaving it in place is harmless.
  end
end
