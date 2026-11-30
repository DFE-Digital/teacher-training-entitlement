return if Institution.institution_type_private_childcare_provider.exists?

country_code_attributes = Importers::CountryCodeAttributes.country_code_attributes_for(
  institution_type: Institution::PRIVATE_CHILDCARE_PROVIDER,
)

CSV.foreach(Rails.root.join("db/seeds/data/private_childcare_providers.csv"), headers: true).each_slice(1000) do |batch|
  institution_records = batch.map do |row|
    {
      name: row["provider_name"],
      address_1: row["address_1"],
      address_2: row["address_2"],
      address_3: row["address_3"],
      town: row["town"],
      postcode: row["postcode"],
      postcode_without_spaces: row["postcode_without_spaces"],
      region: row["region"],
      institution_reference_number: row["provider_urn"],
      institution_type: Institution::PRIVATE_CHILDCARE_PROVIDER,
      open: true,
      created_at: Time.current,
      updated_at: Time.current,
    }.merge(country_code_attributes)
  end

  Institution.insert_all(institution_records)

  Rails.logger.info("Imported #{batch.size} private childcare providers")
end
