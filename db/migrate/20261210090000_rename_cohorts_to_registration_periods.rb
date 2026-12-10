class RenameCohortsToRegistrationPeriods < ActiveRecord::Migration[8.1]
  def up
    safety_assured do
      rename_table :cohorts, :registration_periods

      # Creates view so previous code continues to work before table name change is fully rolled out
      execute <<~SQL
        CREATE VIEW cohorts AS
        SELECT * FROM registration_periods;
      SQL
    end
  end

  def down
    execute "DROP VIEW cohorts;"

    rename_table :registration_periods, :cohorts
  end
end
