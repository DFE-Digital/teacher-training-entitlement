require "rails_helper"

RSpec.describe Registrations::SetSessionValues do
  subject(:service) { described_class.new(wizard:, **session_values) }

  let(:session) { {} }
  let(:journey_slug) { "npd-send-eip" }
  let(:wizard) { instance_double(Registrations::BaseJourneyWizard, session:, journey_slug:) }

  describe "#call" do
    context "when session values are static" do
      let(:session_values) { { registration_started: true } }

      it "stores each value under a string session key" do
        service.call

        expect(session).to eq("registration_started" => true)
      end
    end

    context "when a session value is callable" do
      let(:session_values) do
        {
          after_one_login_redirect: lambda { |wizard|
            {
              journey_slug: wizard.journey_slug,
              step_slug: "continue-to-register",
            }
          },
        }
      end

      it "evaluates the value with the wizard and stringifies nested hash keys" do
        service.call

        expect(session).to eq(
          "after_one_login_redirect" => {
            "journey_slug" => journey_slug,
            "step_slug" => "continue-to-register",
          },
        )
      end
    end
  end
end
