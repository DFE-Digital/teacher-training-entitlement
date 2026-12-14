require "rails_helper"

RSpec.describe "Reception registrations", type: :request do
  let(:teacher) { create(:teacher) }

  before do
    create(:course_cohort)
    allow_any_instance_of(ApplicationController)
      .to receive(:session)
      .and_return({ teacher_id: teacher.id })
  end

  describe "GET /registrations/reception" do
    it "redirects to the reception journey start and allows signed-out visitors" do
      allow_any_instance_of(ApplicationController)
        .to receive(:session)
        .and_return({})

      get "/registrations/reception"

      expect(response).to redirect_to("/registrations/reception/start")

      follow_redirect!

      expect(response).to have_http_status(:ok)
      expect(response.body).to include("Check funding eligibility and register for excellence in reception teaching course")
    end
  end

  describe "GET /registrations/reception/check-answers" do
    it "redirects to the first required step that has not been completed" do
      get "/registrations/reception/check-answers"

      expect(response).to redirect_to("/registrations/reception/course-start-date")
    end
  end

  describe "PATCH /registrations/reception/choose-school" do
    it "shows the search results when changing a saved workplace without JavaScript" do
      course_cohort = create(:course_cohort)
      old_institution = create(:institution)
      new_institution = create(:institution, name: "New workplace to find")
      lead_provider = course_cohort.lead_providers.first

      allow_any_instance_of(ApplicationController)
        .to receive(:session)
        .and_return(
          teacher_id: teacher.id,
          registrations: {
            "course_cohort_ecf_id" => course_cohort.ecf_id,
            "lead_provider_id" => lead_provider.id.to_s,
            "teacher_catchment" => Institution::ENGLAND_SUBDIVISION_CODE,
            "work_setting" => Institution::STATE_FUNDED_INSTITUTION,
            "institution_id" => old_institution.id.to_s,
          },
        )

      patch "/registrations/reception/choose-school",
            params: { "choose-school" => { no_js_institution_search: new_institution.name } }

      expect(response).to have_http_status(:ok)
      expect(response.body).to include(new_institution.name)
    end
  end
end
