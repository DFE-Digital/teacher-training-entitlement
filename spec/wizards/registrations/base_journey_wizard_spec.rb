require "rails_helper"

RSpec.describe Registrations::BaseJourneyWizard do
  describe "#execute_services" do
    let(:wizard) { described_class.allocate }
    let(:service) { double(call: nil) }
    let(:service_class) do
      Class.new do
        def initialize(wizard:); end
      end
    end

    before do
      allow(wizard).to receive_messages(current_step_name: :test_step, step_configurations: { test_step: {
        services: [
          { class_name: ->(_wizard) { service_class }, execute_point: :after_update },
        ],
      } })
      allow(service_class).to receive(:new).with(wizard:).and_return(service)
    end

    it "runs services configured for the requested execution point" do
      expect(service).to receive(:call)

      wizard.execute_services(execute_point: :after_update)
    end

    it "does not run services configured for a different execution point" do
      expect(service).not_to receive(:call)

      wizard.execute_services(execute_point: :before_show)
    end
  end
end
