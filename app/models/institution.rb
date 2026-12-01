class Institution < ApplicationRecord
  include PgSearch::Model

  REDACTED_DATA_STRING = "REDACTED".freeze
  UK_COUNTRY_CODE = "GBR".freeze
  CROWN_DEPENDENCY_COUNTRY_CODES = %w[JEY GGY IMN].freeze
  ENGLAND_SUBDIVISION_CODE = "ENG".freeze
  WALES_SUBDIVISION_CODE = "WLS".freeze

  # Ordered list of institution_type slugs. This is the selector evaluation order:
  # the first selector that matches a row assigns its slug. A GIAS row matching
  # no selector defaults to STATE_FUNDED.
  STATE_FUNDED = "state_funded".freeze
  FURTHER_EDUCATION = "further_education".freeze
  YOUNG_OFFENDER_INSTITUTION = "young_offender_institution".freeze
  HOSPITAL = "hospital".freeze
  MOD_OVERSEAS = "mod_overseas".freeze
  VIRTUAL_SCHOOL = "virtual_school".freeze
  LOCAL_AUTHORITY = "local_authority".freeze
  PRIVATE_CHILDCARE_PROVIDER = "private_childcare_provider".freeze
  OTHER = "other".freeze

  enum :institution_type, {
    STATE_FUNDED => STATE_FUNDED,
    FURTHER_EDUCATION => FURTHER_EDUCATION,
    YOUNG_OFFENDER_INSTITUTION => YOUNG_OFFENDER_INSTITUTION,
    HOSPITAL => HOSPITAL,
    MOD_OVERSEAS => MOD_OVERSEAS,
    VIRTUAL_SCHOOL => VIRTUAL_SCHOOL,
    LOCAL_AUTHORITY => LOCAL_AUTHORITY,
    PRIVATE_CHILDCARE_PROVIDER => PRIVATE_CHILDCARE_PROVIDER,
    OTHER => OTHER,
  }, prefix: true

  INSTITUTION_TYPES = institution_types.keys.freeze

  # Maps institution_type to the legacy API v1 institution_type value.
  # Any slug not listed here is emitted unchanged.
  API_INSTITUTION_TYPE_MAPPING = {
    STATE_FUNDED => "school",
    LOCAL_AUTHORITY => "localauthority",
    PRIVATE_CHILDCARE_PROVIDER => "privatechildcareprovider",
  }.tap { |mapping| mapping.default_proc = ->(_hash, slug) { slug } }.freeze

  NAME_SYNONYMS = { "saint" => "st", "st" => "saint" }.freeze
  SEARCH_LIMIT = 100

  validates :institution_reference_number, presence: true
  validates :alpha3_country_code, :subdivision_code, length: { is: 3 }, allow_nil: true

  pg_search_scope :base_search,
                  against: %i[name town postcode postcode_without_spaces],
                  using: { tsearch: { prefix: true, dictionary: "english", tsvector_column: "search_vector" } }

  scope :not_in_england, lambda {
    where("institutions.alpha3_country_code IS DISTINCT FROM ? OR institutions.subdivision_code IS DISTINCT FROM ?",
          UK_COUNTRY_CODE, ENGLAND_SUBDIVISION_CODE)
  }
  scope :open, -> { where(open: true) }

  def self.search(search_term, location: nil)
    return none if search_term.blank?

    text_matches = base_search(search_term)
    urn_matches = where("institution_reference_number ILIKE ?", "#{sanitize_sql_like(search_term)}%")
    scope = where(id: text_matches.select(:id))
              .or(where(id: urn_matches.select(:id)))
              .limit(SEARCH_LIMIT)

    NAME_SYNONYMS.each do |key, value|
      next unless search_term.downcase.match?(/\b#{key}\b/i)

      synonym_term = search_term.downcase.gsub(key, value)
      synonym_matches = base_search(synonym_term)
      synonym_scope = where(id: synonym_matches.select(:id)).limit(SEARCH_LIMIT)
      return filter_by_location(scope.or(synonym_scope), location).limit(SEARCH_LIMIT)
    end
    filter_by_location(scope, location)
  end

  def self.filter_by_location(scope, location)
    return scope if location.blank?

    pattern = "%#{sanitize_sql_like(location.strip)}%"
    compact = "%#{sanitize_sql_like(location.gsub(/\s+/, ''))}%"
    scope.where(
      "institutions.town ILIKE :p OR institutions.postcode ILIKE :p " \
      "OR institutions.postcode_without_spaces ILIKE :c " \
      "OR institutions.address_1 ILIKE :p OR institutions.address_2 ILIKE :p OR institutions.address_3 ILIKE :p",
      p: pattern, c: compact,
    )
  end

  def urn
    institution_reference_number
  end

  def country_long_name
    return if alpha3_country_code.blank?

    ISO3166::Country.find_country_by_alpha3(alpha3_country_code)&.iso_short_name
  end

  def within_the_uk?
    alpha3_country_code.in?([UK_COUNTRY_CODE, *CROWN_DEPENDENCY_COUNTRY_CODES])
  end

  def in_england?
    alpha3_country_code == UK_COUNTRY_CODE && subdivision_code == ENGLAND_SUBDIVISION_CODE
  end

  def ukprn
    return institution_reference_number if institution_type_local_authority?

    self[:ukprn]
  end

  def eligible_establishment?
    institution_type_state_funded?
  end

  def name
    raw_name = self[:name]
    raw_name unless raw_name == REDACTED_DATA_STRING
  end

  def address
    [address_1, address_2, address_3, town, county, region, postcode].reject(&:blank?) - [REDACTED_DATA_STRING]
  end

  def address_string
    address.join(", ")
  end

  def display_name
    name
  end

  def name_with_address
    [name, address_string].join(" – ")
  end
end
