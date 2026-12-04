class BackfillDeclarationContractAndUpliftValues < ActiveRecord::Migration[8.1]
  disable_ddl_transaction!

  # Plain model so the migration keeps working if the Declaration model changes later.
  class MigrationDeclaration < ApplicationRecord
    self.table_name = "declarations"
    self.inheritance_column = nil
  end

  def up
    # Declarations without a value (not funded, or voided) are worth 0.
    MigrationDeclaration.where(value: nil).in_batches do |batch|
      batch.update_all(value: 0)
    end

    # Declarations created before the uplift had no uplift, so all their value is contract value.
    MigrationDeclaration.where(contract_value: 0, uplift_value: 0).where.not(value: 0).in_batches do |batch|
      batch.update_all("contract_value = value")
    end
  end

  def down
    # Nothing to do: rolling back the previous migration removes the parts, and 0 is a valid value.
  end
end
