require "csv"

class Importers::GiasSchools
  include Importers::CountryCodeAttributes

  OPEN_STATUS_CODES = %w[1 3 4].freeze
  NON_GIAS_INSTITUTION_TYPES = [Institution::PRIVATE_CHILDCARE_PROVIDER, Institution::LOCAL_AUTHORITY].freeze

  class FileNotAvailableError < StandardError; end

  def initialize(refresh_all: false)
    @refresh_all = refresh_all
  end

  def call
    la_names = Set.new

    CSV.foreach(csv_file, headers: true, converters: [gias_converter]) do |row|
      la_names << row["LA (name)"]
      institution = gias_institutions.find_by(institution_reference_number: row["URN"])

      if institution.blank?
        Institution.create!(attributes_from_row(row))
      elsif refresh_all? || institution.last_changed_date.nil?
        institution.update!(attributes_from_row(row))
      elsif row["LastChangedDate"].present? && (institution.last_changed_date < row["LastChangedDate"])
        institution.update!(attributes_from_row(row))
      end
    end

    import_local_authorities(names: la_names.to_a)
  rescue CSV::MalformedCSVError => e
    raise e, e.message + ", line: #{csv_file.gets}"
  ensure
    csv_file.close
    csv_file.unlink
  end

private

  def refresh_all?
    @refresh_all
  end

  def gias_institutions
    Institution.where.not(institution_type: NON_GIAS_INSTITUTION_TYPES).or(Institution.where(institution_type: nil))
  end

  def import_local_authorities(names:)
    existing = Institution.institution_type_local_authority.where(name: names).index_by(&:name)

    names.each do |name|
      attributes = { open: true, **country_code_attributes_for(institution_type: Institution::LOCAL_AUTHORITY) }

      if existing[name].blank?
        Institution.institution_type_local_authority.create!(
          name:,
          institution_reference_number: "LA#{SecureRandom.uuid}",
          **attributes,
        )
      elsif refresh_all?
        existing[name].update!(attributes)
      end
    end
  end

  def gias_converter
    lambda do |value, field_info|
      case field_info.header
      when "TypeOfEstablishment (code)"
        value.to_i
      when "PhaseOfEducation (code)"
        value.to_i
      when "CloseDate", "LastChangedDate"
        Date.parse(value) if value.present?
      else
        value.presence&.to_s
      end
    end
  end

  def attributes_from_row(row)
    institution_type = Importers::Classify.new(row:).call

    {
      name: row["EstablishmentName"],
      address_1: row["Street"],
      address_2: row["Locality"],
      address_3: row["Address3"],
      town: row["Town"],
      county: row["County (name)"],
      postcode: row["Postcode"],
      postcode_without_spaces: row["Postcode"]&.gsub(" ", ""),
      region: row["RSCRegion (name)"],
      institution_reference_number: row["URN"],
      institution_type:,
      ukprn: row["UKPRN"],
      last_changed_date: row["LastChangedDate"],
      open: OPEN_STATUS_CODES.include?(row["EstablishmentStatus (code)"].to_s),
    }.merge(
      country_code_attributes_for(
        institution_type:,
        establishment_type_code: row["TypeOfEstablishment (code)"],
        la_code: row["LA (code)"],
      ),
    )
  end

  def url_for_schools
    date_string = Time.zone.today.strftime("%Y%m%d")
    "https://ea-edubase-api-prod.azurewebsites.net/edubase/downloads/public/edubasealldata#{date_string}.csv"
  end

  def csv_file
    return @csv_file if @csv_file

    uri = URI(url_for_schools)
    tempfile = Tempfile.new

    Net::HTTP.start(uri.host, uri.port, use_ssl: true) do |http|
      request = Net::HTTP::Get.new uri
      http.request request do |response|
        if response.code != "200"
          raise FileNotAvailableError, "Response body: #{response.body}"
        end

        File.open tempfile.path, "w" do |io|
          response.read_body do |chunk|
            converted_chunk = chunk.encode(Encoding::UTF_8, Encoding::ISO8859_1)
            io.write converted_chunk
          end
        end
      end
    end

    @csv_file = tempfile
  end
end
