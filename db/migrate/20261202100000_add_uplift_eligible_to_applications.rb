class AddUpliftEligibleToApplications < ActiveRecord::Migration[8.1]
  def change
    add_column :applications, :uplift_eligible, :boolean, default: false, null: false
  end
end
