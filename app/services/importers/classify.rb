# Assigns an institution_type slug. School selectors are evaluated in the order of
# Institution::INSTITUTION_TYPES and the first match wins; a School matching no
# selector defaults to state_funded. The order is pending Policy confirmation.
#
# Not yet implemented for lack of data: young_offender_institution, mod_overseas
# and virtual_school (see the importer tickets in the institution architecture epic).
class Importers::Classify
  FURTHER_EDUCATION_ESTABLISHMENT_TYPE_CODE = "18".freeze
  HOSPITAL_NAME_PATTERN = /hospital|clinic|therapeutic/i
  ELIGIBLE_ESTABLISHMENT_TYPE_CODES = {
    "1" => "Community school",
    "2" => "Voluntary aided school",
    "3" => "Voluntary controlled school",
    "5" => "Foundation school",
    "6" => "City technology college",
    "7" => "Community special school",
    "8" => "Non-maintained special school",
    "10" => "Other independent special school",
    "12" => "Foundation special school",
    "14" => "Pupil referral unit",
    "15" => "Local authority nursery school",
    "18" => "Further education",
    "24" => "Secure units",
    "26" => "Service children's education",
    "28" => "Academy sponsor led",
    "31" => "Sixth form centres",
    "32" => "Special post 16 institution",
    "33" => "Academy special sponsor led",
    "34" => "Academy converter",
    "35" => "Free schools",
    "36" => "Free schools special",
    "38" => "Free schools alternative provision",
    "39" => "Free schools 16 to 19",
    "40" => "University technical college",
    "41" => "Studio schools",
    "42" => "Academy alternative provision converter",
    "43" => "Academy alternative provision sponsor led",
    "44" => "Academy special converter",
    "45" => "Academy 16-19 converter",
    "46" => "Academy 16 to 19 sponsor led",
  }.freeze

  def initialize(row:)
    @code = row["EstablishmentTypeCode"]
    @name = row["EstablishmentName"]
  end

  def call
    if state_funded_code?
      Institution::STATE_FUNDED
    elsif code == FURTHER_EDUCATION_ESTABLISHMENT_TYPE_CODE
      Institution::FURTHER_EDUCATION
    elsif name.match?(HOSPITAL_NAME_PATTERN)
      Institution::HOSPITAL
    else
      Institution::STATE_FUNDED
    end
  end

private

  attr_reader :name, :code

  def state_funded_code?
    ELIGIBLE_ESTABLISHMENT_TYPE_CODES.key?(code) &&
      code != FURTHER_EDUCATION_ESTABLISHMENT_TYPE_CODE
  end
end
