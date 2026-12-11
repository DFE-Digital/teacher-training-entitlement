class RemoveEmailUpdatesColumnsFromTeachers < ActiveRecord::Migration[8.1]
  def change
    safety_assured do
      remove_column :teachers, :email_updates_status, :enum, enum_type: "email_updates_statuses"
      remove_column :teachers, :email_updates_unsubscribe_key, :string
    end
  end
end
