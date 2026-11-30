return if Institution.where.not(institution_type: [Institution::PRIVATE_CHILDCARE_PROVIDER, Institution::LOCAL_AUTHORITY]).exists?

CSV.foreach(Rails.root.join("db/seeds/data/schools.csv"), headers: true).each_slice(1000) do |batch|
  institution_records = batch.map do |row|
    institution_type = Importers::Classify.new(
      row: { "EstablishmentTypeCode" => row["establishment_type_code"], "EstablishmentName" => row["name"] },
    ).call

    country_code_attributes = Importers::CountryCodeAttributes.country_code_attributes_for(
      institution_type:,
      establishment_type_code: row["establishment_type_code"],
      la_code: row["la_code"],
    )

    {
      name: row["name"],
      address_1: row["address_1"],
      address_2: row["address_2"],
      address_3: row["address_3"],
      town: row["town"],
      county: row["county"],
      postcode: row["postcode"],
      postcode_without_spaces: row["postcode_without_spaces"],
      region: row["region"],
      institution_reference_number: row["urn"],
      institution_type:,
      ukprn: row["ukprn"],
      last_changed_date: row["last_changed_date"],
      open: %w[1 3 4].include?(row["establishment_status_code"]),
      created_at: Time.current,
      updated_at: Time.current,
    }.merge(country_code_attributes)
  end

  Institution.insert_all(institution_records)

  Rails.logger.info("Imported #{batch.size} schools")
end
