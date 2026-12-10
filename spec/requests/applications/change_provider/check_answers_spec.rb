require "rails_helper"

RSpec.describe "Applications::ChangeProvider::CheckAnswers", type: :request do
  let(:application) { create(:application) }
  let(:provider_before_changed) { application.lead_provider }
  let(:new_provider) { create(:lead_provider) }
  let(:teacher) { application.teacher }
  let(:url) { "/applications/#{application.ecf_id}/change-provider/check-answers" }
  let(:session) { { teacher_id: teacher.id, change_provider: { provider_id: session_provider_id } } }
  let(:session_provider_id) { nil }

  before do
    allow_any_instance_of(ApplicationController)
      .to receive(:session)
      .and_return(session)

    create(:course_cohort, lead_provider: new_provider,
                           course: application.course,
                           registration_period: application.registration_period)
  end

  describe "GET /applications/:application_id/change-provider/check-answers" do
    context "with valid provider_id in the session" do
      let(:session_provider_id) { new_provider.id }

      it "renders the index template" do
        get url
        expect(response).to render_template(:index)
      end
    end

    context "with missing provider_id in the session" do
      let(:session_provider_id) { nil }

      it "redirects back to the start page" do
        get url
        expect(response).to redirect_to(application_change_provider_start_index_path(application.ecf_id))
      end
    end

    context "when application is not eligible for change provider" do
      let(:application) { create(:application, :started) }

      it "redirects to the application page" do
        get url
        expect(response).to redirect_to(application_path(application.ecf_id))
      end
    end
  end

  describe "when the session provider is not offered for the application's course cohort" do
    let(:session_provider_id) { create(:lead_provider).id }

    it "redirects to the start page without changing the provider" do
      expect { post url }.not_to(change { application.reload.lead_provider_id })
      expect(response).to redirect_to(application_change_provider_start_index_path(application.ecf_id))
    end
  end

  describe "when the user does not own the application" do
    let(:teacher) { create(:teacher) }
    let(:session_provider_id) { new_provider.id }

    it "does not render the check answers page" do
      get url
      expect(response).to redirect_to(applications_path)
    end

    it "does not change the application provider" do
      expect { post url }.not_to(change { application.reload.lead_provider_id })
      expect(response).to redirect_to(applications_path)
    end
  end

  describe "POST /applications/:application_id/change-provider/check-answers" do
    context "with valid provider_id in the session" do
      let(:session_provider_id) { new_provider.id }

      context "when changing provider fails" do
        it "redirects to the check answers page with a flash message" do
          mocked_service = instance_double(Applications::ChangeLeadProvider, call: nil, errors: ActiveModel::Errors.new(:self).tap { |e| e.add(:base, "bang") })
          allow(Applications::ChangeLeadProvider).to receive(:new).and_return(mocked_service)

          post url
          aggregate_failures do
            last_application = teacher.applications.reload.last
            expect(last_application).not_to be(application)

            expect(response).to redirect_to(application_change_provider_check_answers_path(application.ecf_id))

            expect(flash[:alert][:title]).to eq(I18n.t("applications.change_provider.check_answers.fail.title"))
            expect(flash[:alert][:message]).to eq("bang")
          end
        end
      end

      context "when changing provider succeeds" do
        it "creates updates the application provider and redirects to teacher registrations path" do
          post url

          aggregate_failures do
            expect(response).to redirect_to(application_path(application.ecf_id))
            expect(application.reload.lead_provider.id).to eq(new_provider.id)

            expect(flash[:success][:title]).to eq(I18n.t("applications.change_provider.check_answers.success.title"))
            expect(flash[:success][:message]).to eq(I18n.t("applications.change_provider.check_answers.success.message"))
          end
        end
      end
    end

    context "with missing provider_id in the session" do
      let(:session_provider_id) { nil }

      it "redirects back to the start page" do
        post url
        expect(response).to redirect_to(application_change_provider_start_index_path(application.ecf_id))
      end
    end
  end
end
