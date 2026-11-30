require "rails_helper"

RSpec.describe InstitutionsController do
  describe "#index" do
    before do
      create(:institution, name: "heart", town: "London")
      create(:institution, name: "health", town: "London")
      create(:institution, :closed, name: "heat", town: "London")
      create(:institution, name: "heal", town: "Manchester", postcode: "EC1N 2TD", postcode_without_spaces: "EC1N2TD")
      create(:institution, name: "St Mary's", town: "Manchester")

      create(:institution, :for_local_authority, name: "heap", town: "London")
    end

    it "returns all possible matches" do
      get "/institutions.json?location=&name=hea"

      parsed_response = JSON.parse(response.body)

      expect(parsed_response.size).to be(4)
    end

    it "returns only needed data" do
      get "/institutions.json?location=&name=hea"

      parsed_response = JSON.parse(response.body)

      expect(parsed_response.sample.keys).to eql(%w[id name address])
      expect(parsed_response.sample["address"]).to be_a(String)
    end

    it "searches using a postcode" do
      get "/institutions.json?location=&name=ec1n2td"

      parsed_response = JSON.parse(response.body)

      expect(parsed_response.sample.keys).to eql(%w[id name address])
      expect(parsed_response.sample["address"]).to be_a(String)
    end
  end
end
