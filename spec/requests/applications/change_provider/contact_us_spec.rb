require "rails_helper"

RSpec.describe "Applications::ChangeProvider::ContactUs", type: :request do
  let(:teacher) { create(:teacher) }
  let(:application) { create(:application, :accepted, teacher:) }
  let(:url) { "/applications/#{application.ecf_id}/change-provider/contact-us" }

  before do
    allow_any_instance_of(ApplicationController)
      .to receive(:session)
      .and_return({ teacher_id: teacher.id })
  end

  describe "GET /applications/:application_id/change-provider/contact-us" do
    context "when the application is accepted" do
      it "renders the index template" do
        get url
        expect(response).to render_template(:index)
      end
    end

    context "when the application is not accepted" do
      let(:application) { create(:application, :pending, teacher:) }

      it "redirects to the application" do
        get url
        expect(response).to redirect_to(application_path(application.ecf_id))
      end
    end

    context "when the application does not exist" do
      it "redirects to the applications page" do
        get "/applications/missing-application/change-provider/contact-us"
        expect(response).to redirect_to(applications_path)
      end
    end
  end
end
