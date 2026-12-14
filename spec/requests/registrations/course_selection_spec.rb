require "rails_helper"

RSpec.describe "Course selection registrations", type: :request do
  let(:teacher) { create(:teacher) }

  before do
    create(:course_cohort)
    allow_any_instance_of(ApplicationController)
      .to receive(:session)
      .and_return({ teacher_id: teacher.id })
  end

  describe "GET /registrations/course-selection/start" do
    it "renders the start step from the course-selection wizard" do
      get "/registrations/course-selection/start"

      expect(response).to have_http_status(:ok)
      expect(response.body).to include("Professional development for teachers")
    end
  end

  describe "PATCH /registrations/course-selection/start" do
    it do
      patch "/registrations/course-selection/start"

      expect(response).to redirect_to("/registrations/course-selection/courses")
    end
  end

  context "when signed out" do
    before do
      allow_any_instance_of(ApplicationController)
        .to receive(:session)
        .and_return({})
    end

    it "allows access to steps that do not require authentication" do
      get "/registrations/course-selection/start"

      expect(response).to have_http_status(:ok)
    end

    it "allows submitting steps that do not require authentication" do
      patch "/registrations/course-selection/start"

      expect(response).to redirect_to("/registrations/course-selection/courses")
    end
  end
end
