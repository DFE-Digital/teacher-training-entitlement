require "rails_helper"

RSpec.describe Applications::Resume, type: :model do
  subject(:service) { described_class.new(application:, course_cohort: target_course_cohort) }

  let(:application) { create(:application, :deferred, :with_declaration, course_cohort:) }
  let(:course_cohort) { create(:course_cohort, course:, cohort:, training_starts_at: 2.months.ago.to_date) }
  let(:course) { create(:course) }
  let(:cohort) { create(:cohort, :previous) }

  let(:target_course_cohort) do
    create(:course_cohort,
           course: target_course,
           cohort: target_cohort,
           training_starts_at: 1.day.ago.to_date)
  end

  let(:target_course) { course }
  let(:target_cohort) { create(:cohort, :current) }

  before do
    next if target_course_cohort.course_cohort_providers.exists?(lead_provider: application.lead_provider)

    create(:course_cohort_provider, course_cohort: target_course_cohort, lead_provider: application.lead_provider)
  end

  describe "happy path" do
    it "updates application status" do
      expect { service.call }.to change(application, :status).from(Application::DEFERRED).to(Application::STARTED)
    end

    it "does not update the course_cohort" do
      expect { service.call }.not_to(change { application.reload.course_cohort })
    end

    it "updates the training start date from the new course cohort" do
      expect { service.call }
        .to change { application.reload.training_starts_at }
        .from(course_cohort.training_starts_at)
        .to(target_course_cohort.training_starts_at)
    end
  end

  describe "errors scenarios" do
    (Application::STATUSES - [Application::DEFERRED]).each do |status|
      context "when application is #{status}" do
        let(:application) { create(:application, status, :with_declaration, course_cohort:) }

        it { expect { service.call }.not_to change(application, :status) }
      end
    end

    context "when course cohort is nil" do
      subject(:service) { described_class.new(application:, course_cohort: nil) }

      it { expect { service.call }.not_to change(application, :status) }

      it "adds a single course cohort missing error" do
        service.call

        expect(service.errors[:base]).to eq(["No course cohort found for the given term and academic_year"])
      end
    end

    context "when course cohort has a different course than application" do
      let(:target_course) { create(:course, name: "other course") }

      it { expect { service.call }.not_to change(application, :status) }
    end

    context "when course cohort has a cohort not currently in training" do
      let(:target_course_cohort) { create(:course_cohort, course: target_course, cohort: target_cohort, training_starts_at: 1.day.from_now.to_date) }

      it { expect { service.call }.not_to change(application, :status) }
    end

    context "when course cohort has no provider entry for the application's lead provider" do
      before do
        target_course_cohort.course_cohort_providers.destroy_all
        create(:course_cohort_provider, course_cohort: target_course_cohort, lead_provider: create(:lead_provider))
      end

      it { expect { service.call }.not_to change(application, :status) }

      it "adds the lead provider error" do
        service.call

        expect(service.errors[:base]).to eq(
          ["lead_provider not delivering #{target_course.name} for #{target_course_cohort.term_identifier} - #{target_course_cohort.academic_year}"],
        )
      end
    end
  end
end
