require "rails_helper"

RSpec.describe Importers::GiasSchools do
  let(:date_string) { Time.zone.today.strftime("%Y%m%d") }

  describe "#call" do
    before do
      stub_request(:get, "https://ea-edubase-api-prod.azurewebsites.net/edubase/downloads/public/edubasealldata#{date_string}.csv")
      .with(
        headers: {
          "Accept" => "*/*",
          "Accept-Encoding" => "gzip;q=1.0,deflate;q=0.6,identity;q=0.3",
          "Host" => "ea-edubase-api-prod.azurewebsites.net",
          "User-Agent" => "Ruby",
        },
      )
      .to_return(status: 200, body: File.open(file_fixture("gias_sample.csv"), "r:iso-8859-1:UTF-8").read, headers: {})
      .to_return(status: 200, body: File.open(file_fixture("gias_update.csv"), "r:iso-8859-1:UTF-8").read, headers: {})
      .to_return(status: 200, body: File.open(file_fixture("gias_sample.csv"), "r:iso-8859-1:UTF-8").read, headers: {})
    end

    def gias_institutions
      Institution.where.not(institution_type: Institution::LOCAL_AUTHORITY)
    end

    it "creates institutions that don't exist" do
      expect { subject.call }.to change(gias_institutions, :count).by(99)
    end

    it "does not create duplicates" do
      expect {
        described_class.new.call
        described_class.new.call
      }.to change(gias_institutions, :count).by(99)
    end

    it "creates a local authority institution for each local authority name" do
      rows = CSV.parse(File.open(file_fixture("gias_sample.csv"), "r:iso-8859-1:UTF-8").read, headers: true)
      la_names = rows.map { |row| row["LA (name)"] }.uniq

      expect { subject.call }.to change(Institution.institution_type_local_authority, :count).by(la_names.size)
      expect(Institution.institution_type_local_authority.pluck(:name)).to match_array(la_names)
    end

    it "does not recreate local authority institutions" do
      described_class.new.call

      expect { described_class.new.call }.not_to change(Institution.institution_type_local_authority, :count)
    end

    it "gives local authority institutions England geography" do
      subject.call

      expect(Institution.institution_type_local_authority.pluck(:alpha3_country_code, :subdivision_code).uniq).to eq([%w[GBR ENG]])
    end

    context "when a private childcare provider has the same reference number" do
      let!(:private_childcare_provider) do
        create(:institution, :for_private_childcare_provider, institution_reference_number: "100000", name: "A nursery")
      end

      it "creates the school without updating the private childcare provider" do
        expect { subject.call }.to change(gias_institutions, :count).by(99)

        matching_institutions = Institution.where(institution_reference_number: "100000")

        expect(matching_institutions.pluck(:institution_type)).to contain_exactly(Institution::PRIVATE_CHILDCARE_PROVIDER, Institution::STATE_FUNDED)
        expect(private_childcare_provider.reload.name).to eq("A nursery")
      end
    end

    it "imports institutions correctly" do
      subject.call

      rows = CSV.parse(File.open(file_fixture("gias_sample.csv"), "r:iso-8859-1:UTF-8").read, headers: true)

      rows.each do |row|
        institution = Institution.find_by(institution_reference_number: row["URN"])

        expect(institution.name).to eql(row["EstablishmentName"])
        expect(institution.address_1).to eql(row["Street"])
        expect(institution.address_2).to eql(row["Locality"])
        expect(institution.address_3).to eql(row["Address3"])
        expect(institution.town).to eql(row["Town"])
        expect(institution.county).to eql(row["County (name)"])
        expect(institution.postcode).to eql(row["Postcode"])
        expect(institution.postcode_without_spaces).to eql(row["Postcode"]&.gsub(" ", ""))
        expect(institution.region).to eql(row["RSCRegion (name)"])
        expect(institution.ukprn).to eql(row["UKPRN"])
        expect(institution.last_changed_date ? institution.last_changed_date.strftime("%d-%m-%Y") : "").to eql(row["LastChangedDate"])
        expect(institution.open).to eql(%w[1 3 4].include?(row["EstablishmentStatus (code)"]))
        expect(institution.attributes.symbolize_keys).to include(
          Importers::CountryCodeAttributes.country_code_attributes_for(
            institution_type: institution.institution_type,
            establishment_type_code: row["TypeOfEstablishment (code)"],
            la_code: row["LA (code)"],
          ),
        )
      end
    end

    it "sets Welsh establishments to the Wales subdivision" do
      subject.call

      expect(Institution.find_by(institution_reference_number: "402384")).to have_attributes(alpha3_country_code: "GBR", subdivision_code: "WLS")
    end

    it "applies updates correctly" do
      described_class.new.call

      expect { described_class.new.call }.not_to change(gias_institutions, :count)
      expect(Institution.find_by(institution_reference_number: "100000").name).to eql("The Aldgate School 2")
    end

    context "when there is an institution with nil last_changed_date" do
      before do
        described_class.new.call
        Institution.find_by(institution_reference_number: "100000").update!(last_changed_date: nil)
      end

      it "applies updates correctly" do
        expect { described_class.new.call }.not_to change(gias_institutions, :count)
        expect(Institution.find_by(institution_reference_number: "100000").name).to eql("The Aldgate School 2")
      end
    end

    context "with refresh_all flag" do
      before do
        described_class.new.call
        described_class.new.call
        gias_institutions.update_all(name: "foo")
      end

      it "updates everything" do
        described_class.new(refresh_all: true).call

        expect(Institution.where(name: "foo").count).to be_zero
        expect(Institution.institution_type_local_authority.count).to eq(Institution.institution_type_local_authority.distinct.count(:name))
      end
    end

    context "when the file has an invalid header" do
      before do
        stub_request(:get, "https://ea-edubase-api-prod.azurewebsites.net/edubase/downloads/public/edubasealldata#{date_string}.csv")
          .with(
            headers: {
              "Accept" => "*/*",
              "Accept-Encoding" => "gzip;q=1.0,deflate;q=0.6,identity;q=0.3",
              "Host" => "ea-edubase-api-prod.azurewebsites.net",
              "User-Agent" => "Ruby",
            },
          ).to_return(status: 200, body: File.open(file_fixture("invalid_csv_header.csv"), "r:iso-8859-1:UTF-8").read, headers: {})
      end

      it "raises a CSV::MalformedCSVError with the header line in the message" do
        expect { subject.call }.to raise_error(CSV::MalformedCSVError).with_message(/line: "header one", "/)
      end
    end

    context "when the get request is not successful" do
      before do
        stub_request(:get, "https://ea-edubase-api-prod.azurewebsites.net/edubase/downloads/public/edubasealldata#{date_string}.csv")
          .with(
            headers: {
              "Accept" => "*/*",
              "Accept-Encoding" => "gzip;q=1.0,deflate;q=0.6,identity;q=0.3",
              "Host" => "ea-edubase-api-prod.azurewebsites.net",
              "User-Agent" => "Ruby",
            },
          ).to_return(status: 404, body: "Error from GIAS", headers: {})
      end

      it "raises a custom error" do
        expect { subject.call }.to raise_error(described_class::FileNotAvailableError).with_message(/Error from GIAS/)
      end
    end
  end
end
