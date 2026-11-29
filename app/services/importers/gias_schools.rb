require "csv"

class Importers::GiasSchools
  include Importers::CountryCodeAttributes

  OPEN_STATUS_CODES = %w[1 3 4].freeze

  class FileNotAvailableError < StandardError; end

  def initialize(refresh_all: false)
    @refresh_all = refresh_all
  end

  def call
    la_names = Set.new

    CSV.foreach(csv_file, headers: true, converters: [gias_converter]) do |row|
      la_names << row["LA (name)"]
      institution = Institution.find_by(institution_reference_number: row["URN"])

      if institution.blank?
        Institution.create!(attributes_from_row(row))
        true
      elsif refresh_all? || institution.last_changed_date.nil?
        institution.update!(attributes_from_row(row))
      elsif row["LastChangedDate"].present? && (institution.last_changed_date < row["LastChangedDate"])
        institution.update!(attributes_from_row(row))
      end
    end

    Importers::LocalAuthorities.new(names: la_names.to_a).call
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
      institution_type: Importers::Classify.new(row:).call,
      open: OPEN_STATUS_CODES.include?(row["EstablishmentStatus (code)"].to_s),
    }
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
