# frozen_string_literal: true

require "rails_helper"

RSpec.describe Admin::Applications::APITests::StartedDeclarationsController, type: :request do
  include Helpers::NPQSeparationAdminLogin

  subject { response }

  let(:lead_provider) { create(:lead_provider) }
  let(:application) { create(:application, :accepted, lead_provider:) }
  let!(:delivery_partner) { create(:delivery_partner, lead_providers: { application.cohort => lead_provider }) }

  before { sign_in_as_admin(super_admin: true) }

  describe "#index" do
    before { get admin_applications_api_tests_started_declarations_path(application) }

    it { is_expected.to have_http_status :success }

    it "offers an option to create a declaration without a delivery partner" do
      expect(response.body).to include('value="no_delivery_partner"')
      expect(response.body).to include("No delivery partner")
    end
  end

  describe "#create" do
    let(:api_response) { instance_double(HTTParty::Response, code: 200, parsed_response: { "message" => "ok" }) }
    let(:started_declaration) { instance_double(::APITests::StartedDeclaration, call: api_response) }
    let(:delivery_partner_selection) { delivery_partner.id }
    let(:selected_delivery_partner) { delivery_partner }
    let(:no_delivery_partner) { false }

    before do
      allow(::APITests::StartedDeclaration).to receive(:new).with(
        application:,
        delivery_partner: selected_delivery_partner,
        no_delivery_partner:,
      ).and_return(started_declaration)

      post admin_applications_api_tests_started_declarations_path(application), params: {
        form: { delivery_partner_id: delivery_partner_selection },
      }
    end

    it "calls the started declaration helper with the selected delivery partner" do
      expect(::APITests::StartedDeclaration).to have_received(:new).with(
        application:,
        delivery_partner: selected_delivery_partner,
        no_delivery_partner:,
      )
      expect(started_declaration).to have_received(:call)

      expect(subject).to be_successful
    end

    context "when no delivery partner is selected" do
      let(:delivery_partner_selection) { described_class::NO_DELIVERY_PARTNER_OPTION }
      let(:selected_delivery_partner) { nil }
      let(:no_delivery_partner) { true }

      it "passes the no-partner flag to the started declaration helper" do
        expect(::APITests::StartedDeclaration).to have_received(:new).with(
          application:,
          delivery_partner: nil,
          no_delivery_partner: true,
        )
        expect(started_declaration).to have_received(:call)
        expect(subject).to be_successful
      end
    end
  end
end
