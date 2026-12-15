# frozen_string_literal: true

require "rails_helper"

RSpec.describe Declarations::Create, type: :model do
  subject(:service) { described_class.new(**params) }

  let(:params) do
    {
      application:,
      declaration_type:,
      declaration_date: declaration_date.rfc3339,
      has_passed:,
      delivery_partner_id:,
      secondary_delivery_partner_id:,
    }
  end
  let(:course_cohort_provider) { create(:course_cohort_provider) }
  let(:course_cohort) do
    course_cohort_provider.course_cohort.tap do |course_cohort|
      course_cohort.update!(training_starts_at: 2.months.ago.to_date)
    end
  end
  let(:lead_provider) { course_cohort_provider.lead_provider }
  let(:application) { create(:application, :accepted, course_cohort:, lead_provider:) }
  let(:declaration_date) do
    started_milestone.acceptance_window_start_date_for(
      training_starts_at: application&.training_starts_at || course_cohort.training_starts_at,
    ) + 1.hour
  end

  let(:started_milestone) { course_milestone(course_cohort.course, :started) }
  let(:completed_milestone) { course_milestone(course_cohort.course, :completed) }
  let(:has_passed) { true }
  let(:delivery_partner_id) do
    create(:delivery_partner, lead_providers: { course_cohort.cohort => lead_provider }).ecf_id
  end
  let(:secondary_delivery_partner_id) do
    create(:delivery_partner, lead_providers: { course_cohort.cohort => lead_provider }).ecf_id
  end
  let!(:statement) do
    create(:statement, lead_provider:, course_group: course_cohort.course.course_group)
  end

  RSpec.shared_examples "does not update the application" do
    it do
      expect { service.call }
        .to not_change(ApplicationEvent, :count)
        .and not_change(application, :status)
    end
  end

  describe "started declaration" do
    let(:declaration_type) { "started" }
    let(:params) do
      {
        application:,
        declaration_type:,
        declaration_date: declaration_date.rfc3339,
        delivery_partner_id:,
        secondary_delivery_partner_id:,
      }
    end

    describe "happy paths" do
      it { expect { service.call }.to change(Declaration, :count).by(1) }

      describe "created started declaration" do
        let(:declaration) { service.declaration }

        before { service.call }

        context "when the application is DfE funded" do
          let(:application) { create(:application, :accepted, :with_funded_place, course_cohort:, lead_provider:) }

          it { expect(declaration.declaration_type).to eq(declaration_type) }
          it { expect(declaration.application).to eq(application) }
          it { expect(declaration.declaration_date).to eq(declaration_date) }
          it { expect(declaration.lead_provider).to eq(application.lead_provider) }
          it { expect(declaration.milestone).to eq(started_milestone) }
          it { expect(declaration.delivery_partner.ecf_id).to eq(delivery_partner_id) }
          it { expect(declaration.secondary_delivery_partner.ecf_id).to eq(secondary_delivery_partner_id) }
          it { expect(declaration.statement).to eq(statement) }

          it "records the value without uplift" do
            # teacher funding 100 * started milestone 60%
            expect(declaration).to have_attributes(contract_value: 60, uplift_value: 0, value: 60)
          end
        end

        context "when the application is funding uplift eligible" do
          let(:course_cohort_provider) { create(:course_cohort_provider, teacher_funding: 1000) }
          let(:application) do
            create(:contract_year, :generic, course: course_cohort.course, lead_provider:, uplift_percentage: 0.1)
            create(:application, :accepted, :with_funded_place, course_cohort:, lead_provider:, uplift_eligible: true)
          end

          it "records the value with the uplift" do
            # teacher funding 1000 * started milestone 60% = 600, plus 10% uplift = 60
            expect(declaration).to have_attributes(contract_value: 600, uplift_value: 60, value: 660)
          end
        end

        it "sets the application to started" do
          expect(application.reload).to be_started_status
          expect(application.state_changes.last&.event).to eq(Application::STARTED)
        end

        context "when the application is not DfE funded" do
          let(:application) { create(:application, :accepted, :without_funded_place, course_cohort:, lead_provider:) }

          it { expect(declaration).to have_attributes(contract_value: 0, uplift_value: 0, value: 0) }
        end
      end

      it "does not create an participant outcome" do
        expect { service.call }.not_to change(Outcome, :count)
      end

      context "when no statement exist" do
        let(:statement) { nil }

        before { service.call }

        it { expect(service.declaration.statement).to be_present }
      end

      context "when secondary delivery partner omitted" do
        let(:secondary_delivery_partner_id) { nil }

        before { service.call }

        it { expect(service.declaration.secondary_delivery_partner).to be_nil }
      end

      context "when application has a voided started declaration" do
        let(:application) do
          create(:application, :accepted, :with_declaration, course_cohort:, lead_provider:)
        end

        before { application.declarations.where(declaration_type:).first.mark_voided! }

        it { expect { service.call }.to change(Declaration, :count).by(1) }
      end
    end

    context "when has_passed is given" do
      let(:params) { super().merge(has_passed: true) }

      it { is_expected.to have_error(:has_passed, :present) }
    end

    describe "error scenarios" do
      context "when application already started" do
        before { application.update_column(:status, :started) }

        it { is_expected.to have_error(:application, :not_startable) }
      end

      context "when delivery_partner_id is omitted" do
        let(:delivery_partner_id) { nil }

        it { is_expected.to validate_param(:delivery_partner_id).with_message("The property '#/delivery_partner_id' is missing") }
      end

      context "when application receives `completed declaration` before `started declaration`" do
        let(:declaration_type) { "completed" }

        it { is_expected.to have_error(:declaration_type, :out_of_order) }
      end

      context "when application already has a started declaration" do
        let(:application) { create(:application, :accepted, :with_declaration, course_cohort:, lead_provider:) }

        it { is_expected.to validate_param(:base).with_message("A declaration has already been submitted that will be, or has been, paid for this event") }
      end

      context "when declaration_date is before milestone acceptance_window_start_date" do
        let(:declaration_date) { started_milestone.acceptance_window_start_date_for(training_starts_at: application.training_starts_at) - 1.hour }

        it { is_expected.to validate_param(:declaration_date).with_message("Enter a '#/declaration_date' that's on or after the schedule start.") }
      end

      context "when delivery-partner is not found" do
        let(:delivery_partner_id) { "bad-id" }

        it { is_expected.to validate_param(:delivery_partner_id).with_message("The property '#/delivery_partner_id' does not exist") }
      end

      context "when secondary delivery partner is not found" do
        let(:secondary_delivery_partner_id) { "bad-id" }

        it { is_expected.to validate_param(:secondary_delivery_partner_id).with_message("The property '#/secondary_delivery_partner_id' does not exist") }
      end
    end
  end

  describe "completed declaration" do
    let(:declaration_type) { "completed" }
    let(:declaration_date) { completed_milestone.acceptance_window_start_date_for(training_starts_at: application.training_starts_at) + 1.hour }
    let!(:application) do
      create(:application, :started, :with_declaration, course_cohort:, lead_provider:)
    end

    describe "happy paths" do
      it { expect { service.call }.to change(Declaration, :count).by(1) }
      it { expect { service.call }.to change(Outcome, :count).by(1) }

      context "when no statement exist" do
        let(:statement) { nil }

        before { service.call }

        it { expect(service.declaration.statement).to be_present }
      end

      context "when application has a voided completed declaration" do
        before do
          application.declarations << create(:declaration, :voided, declaration_type:, application:, milestone: completed_milestone)
        end

        it "sets the application to completed" do
          service.call

          expect(application.reload).to be_completed_status
          expect(application.state_changes.last&.event).to eq(Application::COMPLETED)
        end

        it { expect { service.call }.to change(Declaration, :count).by(1) }
      end

      context "when the application has resumed in a different cohort" do
        let(:resume_cohort) { create(:cohort, :next) }
        let(:course_cohort) { create(:course_cohort, cohort: resume_cohort, training_starts_at: 2.months.ago.to_date) }
        let(:started_declaration) { application.declarations.started_declaration_type.first }

        let(:delivery_partner_id) do
          create(:delivery_partner,
                 lead_providers: {
                   course_cohort.cohort => lead_provider,
                 }).ecf_id
        end
        let(:secondary_delivery_partner_id) do
          create(:delivery_partner,
                 lead_providers: {
                   course_cohort.cohort => lead_provider,
                 }).ecf_id
        end

        before do
          course_cohort.course_cohort_providers.find_or_create_by!(lead_provider:)
          application.update!(course_cohort:)
        end

        it "uses the correct milestone" do
          expect { service.call }.to change(Declaration, :count).by(1)
          expect(service.declaration.milestone).to eq(completed_milestone)
        end
      end
    end

    describe "error scenarios" do
      let(:completed_milestone) { course_cohort.milestones.detect(&:completed_declaration_type?) }

      context "when application already completed" do
        before { application.update_column(:status, :completed) }

        it { is_expected.to have_error(:application, :not_completable) }
      end

      context "when application already have a completed declaration" do
        before do
          # completed_milestone.update!(acceptance_window_start_offset: 0)
          application.declarations << create(:declaration, :eligible, declaration_type:, application:)
        end

        it { is_expected.to validate_param(:base).with_message("A declaration has already been submitted that will be, or has been, paid for this event") }

        it_behaves_like "does not update the application"
      end

      context "when application `has_passed` field has wrong value" do
        let(:has_passed) { "bad-value" }
        let(:error_message) { "Enter 'true' or 'false' in the '#/has_passed' field to indicate whether this participant has passed or failed their course." }

        it { is_expected.to have_error(:has_passed, :invalid, error_message) }
      end

      context "when no started declaration exists" do
        let!(:application) { create(:application, :accepted, course_cohort:, lead_provider:) }

        it { is_expected.to have_error(:declaration_type, :out_of_order) }
      end
    end
  end

  describe "common error scenarios" do
    let(:declaration_type) { "started" }

    context "with ineligible applications with no institution" do
      let(:has_passed) { nil }
      let(:secondary_delivery_partner_id) { nil }
      let(:application) do
        create(:application, :accepted, :without_funded_place, institution: nil, course_cohort:, lead_provider:)
      end

      context "when a delivery partner is provided" do
        it do
          expect(subject).to validate_param(:delivery_partner_id)
            .with_message("The property '#/delivery_partner_id' can only be specified for applications linked to an institution in England.")
        end
      end

      context "when a delivery partner is not provided" do
        let(:delivery_partner_id) { nil }

        it "creates the declaration without a delivery partner" do
          expect { service.call }.to change(Declaration, :count).by(1)
          expect(service.declaration.declaration_type).to eq(declaration_type)
          expect(service.declaration.delivery_partner).to be_nil
        end
      end
    end

    context "when application missing" do
      let(:application) { nil }

      it { is_expected.to have_error(:application, :blank) }
    end

    context "when application has status different from `accepted`" do
      context "when pending" do
        let(:application) { create(:application, :pending, course_cohort:, lead_provider:) }

        it { is_expected.to validate_param(:application).with_message("The application current state does not allow declaration creation.") }

        it_behaves_like "does not update the application"
      end

      context "when rejected" do
        let(:application) { create(:application, :rejected, course_cohort:, lead_provider:) }

        it { is_expected.to validate_param(:application).with_message("The application current state does not allow declaration creation.") }

        it_behaves_like "does not update the application"
      end

      context "when deferred" do
        let(:application) { create(:application, :deferred, course_cohort:, lead_provider:) }

        it { is_expected.to validate_param(:application).with_message("The application current state does not allow declaration creation.") }

        it_behaves_like "does not update the application"
      end

      context "when withdrawn" do
        let(:application) { create(:application, :withdrawn, course_cohort:, lead_provider:) }

        it { is_expected.to validate_param(:application).with_message("The application current state does not allow declaration creation.") }

        it_behaves_like "does not update the application"
      end
    end

    context "when application declaration-type is wrong" do
      context "when value missing" do
        let(:declaration_type) { nil }

        it "adds a declaration_type presence error" do
          expect(service).to have_error(:declaration_type, :blank)
        end

        it_behaves_like "does not update the application"
      end

      context "when value unknown" do
        let(:declaration_type) { "foo" }

        it { is_expected.to have_error(:declaration_type, :inclusion) }

        it_behaves_like "does not update the application"
      end
    end

    context "when declaration_type is out of order" do
      let(:declaration_type) { "retained-1" }
      let(:declaration_date) { retained_milestone.acceptance_window_start_date_for(training_starts_at: application.training_starts_at) + 1.hour }
      let!(:retained_milestone) do
        create(:milestone, declaration_type: "retained-1", course: course_cohort.course,
                           acceptance_window_start_offset: started_milestone.acceptance_window_start_offset + 1,
                           acceptance_window_end_offset: started_milestone.acceptance_window_start_offset + 2)
      end

      before do
        completed_milestone.update!(
          acceptance_window_start_offset: retained_milestone.acceptance_window_start_offset + 1,
          acceptance_window_end_offset: retained_milestone.acceptance_window_end_offset + 1,
        )
      end

      context "when previous milestone has no declaration" do
        it { is_expected.to have_error(:declaration_type, :out_of_order) }

        it_behaves_like "does not update the application"
      end

      context "when previous milestone has a billable declaration" do
        let(:has_passed) { nil }

        before do
          application.declarations << create(:declaration, :eligible, declaration_type: "started", application:, milestone: started_milestone)
          application.update_column(:status, :started)
        end

        it { expect { service.call }.to change(Declaration, :count).by(1) }

        it "creates the retained declaration with delivery partners" do
          service.call

          expect(service.declaration).to have_attributes(
            delivery_partner: have_attributes(ecf_id: delivery_partner_id),
            secondary_delivery_partner: have_attributes(ecf_id: secondary_delivery_partner_id),
          )
        end

        context "when has_passed is given" do
          let(:has_passed) { true }

          it { is_expected.to have_error(:has_passed, :present) }
        end

        context "when delivery_partner_id is omitted" do
          let(:delivery_partner_id) { nil }

          it { is_expected.to have_error(:delivery_partner_id, :blank) }
        end

        context "when secondary_delivery_partner_id is omitted" do
          let(:secondary_delivery_partner_id) { nil }

          it { expect { service.call }.to change(Declaration, :count).by(1) }
        end
      end
    end
  end
end
