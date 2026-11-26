class RenameParticipantOutcomeTable < ActiveRecord::Migration[8.1]
  def up
    safety_assured do
      rename_table :participant_outcomes, :outcomes

      # Creates view so previous code continues to work before table name change is fully rolled out
      execute <<~SQL
        CREATE VIEW participant_outcomes AS
        SELECT * FROM outcomes;
      SQL
    end
  end

  def down
    execute "DROP VIEW participant_outcomes;"

    rename_table :outcomes, :participant_outcomes
  end
end
