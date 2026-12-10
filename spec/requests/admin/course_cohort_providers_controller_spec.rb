require "rails_helper"

RSpec.describe Admin::CourseCohortProvidersController, type: :request do
  include Helpers::NPQSeparationAdminLogin

  let(:course) { create(:course) }
  let(:lead_provider) { create(:lead_provider) }
  let!(:course_cohort) { create(:course_cohort, course:, lead_provider:) }

  before { sign_in_as_admin(super_admin:) }

  context "when logged in as super admin" do
    let(:super_admin) { true }

    describe "#show" do
      before { get admin_course_cohort_provider_path(course_cohort) }

      it { expect(response).to have_http_status(:success) }
    end

    describe "#update" do
      let!(:new_lead_provider) { create(:lead_provider) }

      let(:request) do
        patch admin_course_cohort_provider_path(course_cohort),
              params: {
                course_cohort: {
                  lead_providers: {
                    new_lead_provider.id => {
                      id: new_lead_provider.id,
                      teacher_funding: 700,
                      recruitment_target: 150,
                    },
                  },
                },
              }
      end

      it "updates the providers for the course cohort" do
        expect { request }.to change(course_cohort.course_cohort_providers, :count).by(1)

        expect(response).to redirect_to(cohort_admin_course_cohort_path(course, course_cohort.registration_period))
      end
    end
  end

  context "when logged in as normal admin" do
    let(:super_admin) { false }

    describe "#show" do
      before { get admin_course_cohort_provider_path(course_cohort) }

      it "redirects to the sign in page" do
        expect(response).to redirect_to(sign_in_path)
      end

      it "flashes the unauthorized alert" do
        expect(flash[:alert]).to eq({ title: "Unauthorized", message: "Sign in with your administrator account" })
      end
    end
  end
end
