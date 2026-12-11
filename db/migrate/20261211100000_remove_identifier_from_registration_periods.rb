class RemoveIdentifierFromRegistrationPeriods < ActiveRecord::Migration[8.1]
  def up
    safety_assured do
      remove_index :registration_periods, :identifier, name: "index_registration_periods_on_identifier"
      remove_column :registration_periods, :identifier

      execute <<~SQL
        CREATE UNIQUE INDEX index_registration_periods_on_start_year_and_month
        ON registration_periods (start_year, (EXTRACT(MONTH FROM registration_starts_at)));
      SQL
    end
  end

  def down
    safety_assured do
      execute "DROP INDEX index_registration_periods_on_start_year_and_month;"

      add_column :registration_periods, :identifier, :string

      execute <<~SQL
        UPDATE registration_periods
        SET identifier = LOWER(start_year::text || '-' || TRIM(TO_CHAR(registration_starts_at, 'FMMonth')));
      SQL

      change_column_null :registration_periods, :identifier, false
      add_index :registration_periods, :identifier, unique: true
    end
  end
end
