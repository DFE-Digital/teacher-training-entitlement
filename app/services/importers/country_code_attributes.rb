module Importers
  module CountryCodeAttributes
    WALES_ESTABLISHMENT_TYPE_CODE = "30".freeze
    NOT_IN_ENGLAND_LA_CODES = %w[000 673 702 704 708].freeze
    ENGLAND_ONLY_INSTITUTION_TYPES = [
      Institution::PRIVATE_CHILDCARE_PROVIDER,
      Institution::LOCAL_AUTHORITY,
    ].freeze

  module_function

    # GIAS rows (any institution type other than private childcare providers and
    # local authorities) carry the establishment type and LA codes needed to tell
    # England, Wales and non-England establishments apart.
    def country_code_attributes_for(institution_type:, establishment_type_code: nil, la_code: nil)
      institution_type = institution_type.to_s

      if ENGLAND_ONLY_INSTITUTION_TYPES.include?(institution_type)
        england_attributes
      elsif institution_type.blank?
        no_country_attributes
      elsif uk_establishment?(establishment_type_code.to_s, la_code.to_s.presence)
        subdivision_code = establishment_type_code.to_s == WALES_ESTABLISHMENT_TYPE_CODE ? Institution::WALES_SUBDIVISION_CODE : Institution::ENGLAND_SUBDIVISION_CODE
        { alpha3_country_code: Institution::UK_COUNTRY_CODE, subdivision_code: }
      else
        no_country_attributes
      end
    end

    def england_attributes
      { alpha3_country_code: Institution::UK_COUNTRY_CODE, subdivision_code: Institution::ENGLAND_SUBDIVISION_CODE }
    end

    def no_country_attributes
      { alpha3_country_code: nil, subdivision_code: nil }
    end

    def uk_establishment?(establishment_type_code, la_code)
      establishment_type_code == WALES_ESTABLISHMENT_TYPE_CODE ||
        NOT_IN_ENGLAND_LA_CODES.exclude?(la_code)
    end
  end
end
