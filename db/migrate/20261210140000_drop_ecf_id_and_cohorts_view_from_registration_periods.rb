class DropEcfIdAndCohortsViewFromRegistrationPeriods < ActiveRecord::Migration[8.1]
  def up
    safety_assured do
      execute "DROP VIEW IF EXISTS cohorts;"

      remove_column :registration_periods, :ecf_id
    end
  end

  def down
    add_column :registration_periods, :ecf_id, :uuid
    add_index :registration_periods, :ecf_id, unique: true

    execute <<~SQL
      CREATE VIEW cohorts AS
      SELECT * FROM registration_periods;
    SQL
  end
end
