# frozen_string_literal: true

require "rails_helper"

RSpec.describe Declarations::Void, type: :model do
  let(:statement) { create(:statement, :next_output_fee) }
  let(:course_cohort) { create(:course_cohort) }
  let(:application) { create(:application, status: Application::STARTED, course_cohort:, lead_provider: statement.lead_provider) }
  let(:declaration_trait) { :started }
  let(:declaration) { create(:declaration, declaration_trait, application:, lead_provider: statement.lead_provider, course_cohort:, value: 100) }

  subject(:service) { described_class.new(declaration:) }

  describe "validations" do
    context "when voiding the declaration" do
      context "when the application has been completed and the declaration is started" do
        let(:declaration_trait) { :started }
        let(:application) { create(:application, status: Application::COMPLETED, course_cohort:, lead_provider: statement.lead_provider) }

        it do
          expect(service).to have_error(:base, :application_status_completed,
                                        I18n.t("activemodel.errors.models.declarations/void.attributes.base.application_status_completed"))

          expect(service).to have_error(:base, :not_voidable_to_accepted_status,
                                        I18n.t("activemodel.errors.models.declarations/void.attributes.base.not_voidable_to_accepted_status"))
        end
      end

      context "when the application has been completed and the declaration is also completed" do
        let(:declaration_trait) { :completed }
        let(:application) { create(:application, status: Application::STARTED, course_cohort:, lead_provider: statement.lead_provider) }

        it do
          expect(service).to have_error(:base, :not_voidable_to_started_status,
                                        I18n.t("activemodel.errors.models.declarations/void.attributes.base.not_voidable_to_started_status"))
        end
      end

      context "when the application has been completed and the declaration is completed" do
        let(:declaration_trait) { :completed }
        let(:application) { create(:application, status: Application::COMPLETED, course_cohort:, lead_provider: statement.lead_provider) }

        it {
          service.call
          expect(service.errors).to be_blank
        }
      end

      context "when the application has been deferred" do
        let(:declaration_trait) { :completed }
        let(:application) { create(:application, status: Application::DEFERRED, course_cohort:, lead_provider: statement.lead_provider) }

        it "does not void the declaration or update the application" do
          expect { service.call }.to(
            not_change { declaration.reload.state }
              .and(not_change { application.reload.status }),
          )

          expect(service).to have_error(
            :base,
            :application_status_deferred,
            I18n.t("activemodel.errors.models.declarations/void.attributes.base.application_status_deferred"),
          )
        end
      end

      context "when the declaration is already voided" do
        let(:declaration_trait) { :voided }

        it {
          service.call
          expect(service).to have_error(:base, :already_voided, "This declaration has already been voided.")
        }
      end
    end
  end

  Declaration::VOIDABLE_STATES.each do |declaration_state|
    context "when voiding a #{declaration_state} declaration" do
      let(:declaration_trait) { declaration_state }

      it { expect { service.call }.to change { declaration.reload.state }.from(declaration_state).to("voided") }
      it { expect { service.call }.to change { declaration.reload.value }.from(100).to(nil) }

      it "calls the void participant outcome service" do
        service_double = instance_double(ParticipantOutcomes::Void)
        allow(service_double).to receive(:void_outcome)
        expect(service_double).to receive(:void_outcome)

        allow(ParticipantOutcomes::Void).to receive(:new).with(declaration:).and_return(service_double)
        expect(ParticipantOutcomes::Void).to receive(:new).with(declaration:)

        service.call
      end
    end
  end

  describe "reason" do
    it "stores the reason on the voided declaration" do
      described_class.new(declaration:, reason: "declaration_error").call

      expect(declaration.reload.state_reason).to eq("declaration_error")
    end

    it "leaves state_reason blank without a reason" do
      service.call

      expect(declaration.reload.state_reason).to be_nil
    end
  end

  describe "Updating application status when voiding" do
    context "when voiding a started declaration" do
      let(:declaration_trait) { :started }

      it "creates exactly one state change" do
        expect { subject.call }.to change { application.state_changes.count }.by(1)

        expect(application.reload.status).to eq(Application::ACCEPTED)
        expect(application.state_changes.last.status).to eq(Application::ACCEPTED)
        expect(application.state_changes.last.reason).to eq("started declaration voided")
      end
    end

    context "when voiding a completed declaration" do
      let(:declaration_trait) { :completed }
      let(:application) { create(:application, status: Application::COMPLETED, course_cohort:, lead_provider: statement.lead_provider) }

      it "creates exactly one state change" do
        expect { subject.call }.to change { application.state_changes.count }.by(1)

        expect(application.reload.status).to eq(Application::STARTED)
        expect(application.state_changes.last.status).to eq(Application::STARTED)
        expect(application.state_changes.last.reason).to eq("completed declaration voided")
      end
    end
  end
end
