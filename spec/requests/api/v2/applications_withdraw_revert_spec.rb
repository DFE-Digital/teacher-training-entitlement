require "rails_helper"

RSpec.describe "API V2 application withdraw and revert-to-pending endpoints", type: :request do
  include_context "with API V2 enabled"

  let(:current_lead_provider) { create(:lead_provider) }
  let(:application) { create(:application, :started, lead_provider: current_lead_provider) }
  let(:json) { JSON.parse(response.body) }

  def envelope(attributes = {}, type = "application")
    { data: { type:, attributes: } }
  end

  def withdraw(id = application.ecf_id, lead_provider: current_lead_provider, query: "", body: envelope({ status_reason: "other" }))
    api_put("/api/v2/applications/#{id}/withdraw#{query}", lead_provider:, params: body)
  end

  def revert(id = application.ecf_id, lead_provider: current_lead_provider, query: "", body: envelope({ status_reason: "accepted_by_error" }))
    api_put("/api/v2/applications/#{id}/revert-to-pending#{query}", lead_provider:, params: body)
  end

  describe "PUT /api/v2/applications/:id/withdraw" do
    it "withdraws the application and exposes the reason" do
      withdraw

      expect(json["data"]["attributes"]).to include("status" => "withdrawn", "status_reason" => "other")
    end

    it "rejects a repeat withdrawal without changing the reason" do
      withdraw

      expect { withdraw(body: envelope({ status_reason: "started-in-error" })) }
        .not_to(change { application.state_changes.count })
      expect(response).to have_http_status(:unprocessable_content)
      expect(application.state_changes.where(event: "withdrawn").last.reason).to eq("other")
    end

    it "records a withdrawn history event with the reason" do
      expect { withdraw }.to change { application.application_events.where(event: "withdrawn").count }.by(1)
      expect(application.application_events.where(event: "withdrawn").last.reason).to eq("other")
    end

    context "when the application is deferred" do
      let(:application) { create(:application, :deferred, lead_provider: current_lead_provider) }

      it "withdraws it" do
        withdraw

        expect(json["data"]["attributes"]).to include("status" => "withdrawn")
      end
    end

    it "returns 422 for a reason outside the approved set and changes nothing" do
      expect { withdraw(body: envelope({ status_reason: "bored" })) }
        .not_to(change { application.reload.slice(:status, :funded_place, :eligible_for_funding) })
      expect(response).to have_http_status(:unprocessable_content)
    end

    it "returns 422 for a missing reason" do
      withdraw(body: envelope)

      expect(response).to have_http_status(:unprocessable_content)
    end

    it "returns 400 for an unsupported include and changes nothing" do
      expect { withdraw(query: "?include=bogus") }.not_to(change { application.reload.status })
      expect(response).to have_http_status(:bad_request)
    end

    it "includes the linked teacher once" do
      withdraw(query: "?include=teacher")

      expect(json["included"].map { |r| [r["id"], r["type"], r["attributes"]["ecf_id"]] })
        .to eq([[API::V2::TeacherSerializer.identifier(application.user), "teacher", application.user.ecf_id]])
    end

    context "when the application changed provider" do
      include_context "with application which changed provider"

      it "forbids the former provider" do
        expect { withdraw(lead_provider: old_lead_provider) }.not_to(change { application.state_changes.count })
        expect(response).to have_http_status(:forbidden)
      end
    end

    it "returns 404 for a never-assigned provider" do
      withdraw(lead_provider: create(:lead_provider))

      expect(response).to have_http_status(:not_found)
    end
  end

  describe "PUT /api/v2/applications/:id/revert-to-pending" do
    let(:application) { create(:application, :accepted, lead_provider: current_lead_provider) }

    it "reverts the application to pending and resets the funded place" do
      revert

      expect(json["data"]["attributes"]).to include("status" => "pending", "funding" => hash_including("confirmed" => nil))
    end

    it "stores the supplied reason on the state change" do
      revert(body: envelope({ status_reason: "rejected_by_error" }))

      expect(application.state_changes.where(event: Application::PENDING).last.reason).to eq("rejected_by_error")
    end

    it "records a pending history event" do
      expect { revert }.to change { application.application_events.where(event: "pending").count }.by(1)
    end

    it "returns 422 for a reason outside the allowed set and changes nothing" do
      expect { revert(body: envelope({ status_reason: "provider-error" })) }.not_to(change { application.reload.status })
      expect(response).to have_http_status(:unprocessable_content)
    end

    it "returns 422 when the reason is missing" do
      expect { revert(body: envelope) }.not_to(change { application.reload.status })
      expect(response).to have_http_status(:unprocessable_content)
    end

    context "when the application is rejected" do
      let(:application) { create(:application, :rejected, lead_provider: current_lead_provider) }

      it "does not allow the admin-only transition" do
        expect { revert }.not_to(change { application.reload.status })
        expect(response).to have_http_status(:unprocessable_content)
      end
    end

    context "with a declaration that cannot be reverted" do
      before { create(:declaration, :eligible, application:, course_cohort: application.course_cohort) }

      it "changes nothing" do
        expect { revert }.not_to(change { [application.reload.status, application.funded_place, application.declarations.pluck(:state)] })
        expect(response).to have_http_status(:unprocessable_content)
      end
    end

    it "returns 400 for an unsupported include and changes nothing" do
      expect { revert(query: "?include=bogus") }.not_to(change { application.reload.status })
      expect(response).to have_http_status(:bad_request)
    end

    it "includes the linked teacher once" do
      revert(query: "?include=teacher")

      expect(json["included"].map { |r| [r["id"], r["type"], r["attributes"]["ecf_id"]] })
        .to eq([[API::V2::TeacherSerializer.identifier(application.user), "teacher", application.user.ecf_id]])
    end

    context "when the application changed provider" do
      include_context "with application which changed provider"

      it "forbids the former provider" do
        expect { revert(lead_provider: old_lead_provider) }.not_to(change { application.state_changes.count })
        expect(response).to have_http_status(:forbidden)
      end
    end

    it "returns 404 for a never-assigned provider" do
      revert(lead_provider: create(:lead_provider))

      expect(response).to have_http_status(:not_found)
    end
  end
end
