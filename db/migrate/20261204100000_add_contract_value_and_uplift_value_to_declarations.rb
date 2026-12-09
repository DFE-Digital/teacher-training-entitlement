class AddContractValueAndUpliftValueToDeclarations < ActiveRecord::Migration[8.1]
  def change
    add_column :declarations, :contract_value, :decimal, null: false, default: 0
    add_column :declarations, :uplift_value, :decimal, null: false, default: 0
  end
end
