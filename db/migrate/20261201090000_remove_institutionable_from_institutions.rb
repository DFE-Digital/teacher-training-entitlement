class RemoveInstitutionableFromInstitutions < ActiveRecord::Migration[8.1]
  FURTHER_EDUCATION_CODE = "18".freeze
  STATE_FUNDED_CODES = %w[
    1 2 3 5 6 7 8 10 12 14 15 24 26 28 31 32 33 34 35 36 38 39 40 41 42 43 44 45 46
  ].freeze
  HOSPITAL_NAME_PATTERN = "hospital|clinic|therapeutic".freeze

  def up
    add_column :institutions, :ukprn, :string
    add_column :institutions, :last_changed_date, :date

    safety_assured do
      backfill_schools
      backfill_private_childcare_providers
      backfill_local_authorities

      remove_column :institutions, :institutionable_type
      remove_column :institutions, :institutionable_id
    end
  end

  def down
    raise ActiveRecord::IrreversibleMigration
  end

private

  def backfill_schools
    execute <<~SQL.squish
      UPDATE institutions
      SET ukprn = schools.ukprn,
          last_changed_date = schools.last_changed_date,
          open = COALESCE(institutions.open, schools.establishment_status_code IN ('1', '3', '4')),
          institution_type = COALESCE(institutions.institution_type, CASE
            WHEN schools.establishment_type_code IN (#{quoted_list(STATE_FUNDED_CODES)}) THEN 'state_funded'
            WHEN schools.establishment_type_code = '#{FURTHER_EDUCATION_CODE}' THEN 'further_education'
            WHEN institutions.name ~* '#{HOSPITAL_NAME_PATTERN}' THEN 'hospital'
            ELSE 'state_funded'
          END)
      FROM schools
      WHERE institutions.institutionable_type = 'School'
        AND institutions.institutionable_id = schools.id
    SQL
  end

  def backfill_private_childcare_providers
    execute <<~SQL.squish
      UPDATE institutions
      SET open = COALESCE(institutions.open, private_childcare_providers.disabled_at IS NULL),
          institution_type = COALESCE(institutions.institution_type, 'private_childcare_provider')
      FROM private_childcare_providers
      WHERE institutions.institutionable_type = 'PrivateChildcareProvider'
        AND institutions.institutionable_id = private_childcare_providers.id
    SQL
  end

  def backfill_local_authorities
    execute <<~SQL.squish
      UPDATE institutions
      SET open = COALESCE(open, TRUE),
          institution_type = COALESCE(institution_type, 'local_authority')
      WHERE institutionable_type = 'LocalAuthority'
    SQL
  end

  def quoted_list(values)
    values.map { |value| connection.quote(value) }.join(", ")
  end
end
