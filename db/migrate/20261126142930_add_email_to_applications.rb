class AddEmailToApplications < ActiveRecord::Migration[8.1]
  disable_ddl_transaction!

  def up
    add_column :applications, :email, :string, if_not_exists: true

    safety_assured do
      execute <<~SQL.squish
        UPDATE applications
        SET email = teachers.email
        FROM teachers
        WHERE teachers.id = applications.teacher_id
      SQL
    end
  end

  def down
    remove_column :applications, :email
  end
end
