require "rails_helper"

RSpec.describe "API V2 application accept and reject endpoints", type: :request do
  include_context "with API V2 enabled"

  let(:current_lead_provider) { create(:lead_provider) }
  let(:application) { create(:application, lead_provider: current_lead_provider) }
  let(:json) { JSON.parse(response.body) }
  let(:params) { envelope }

  def envelope(attributes = {}, type = "application")
    { data: { type:, attributes: } }
  end

  def accept(id = application.ecf_id, lead_provider: current_lead_provider, query: "", body: params)
    api_put("/api/v2/applications/#{id}/accept#{query}", lead_provider:, params: body)
  end

  def reject(id = application.ecf_id, lead_provider: current_lead_provider, query: "", body: params)
    api_put("/api/v2/applications/#{id}/reject#{query}", lead_provider:, params: body)
  end

  describe "PUT /api/v2/applications/:id/accept" do
    let(:params) { envelope({ funding: { confirmed: true } }) }

    context "with a pending, eligible application" do
      before { application.update!(funding_eligibility: FundingEligibility::FUNDED_ELIGIBILITY_RESULT.to_s) }

      it "returns the updated application resource" do
        accept

        expect([response.status, response.media_type, json["data"]["id"], json["data"]["attributes"]["status"]])
          .to eq([200, "application/vnd.api+json", application.ecf_id, "accepted"])
      end

      it "confirms funding" do
        accept

        expect(json["data"]["attributes"]["funding"]["confirmed"]).to be(true)
      end

      it "omits included without include" do
        accept

        expect(json).not_to have_key("included")
      end

      it "includes the linked teacher once" do
        accept(query: "?include=teacher")

        expect(json["included"].map { |r| r.slice("type", "id") }).to eq(
          [{ "type" => "teacher", "id" => application.teacher.trn.presence || application.teacher.ecf_id }],
        )
      end
    end

    it "returns 400 for an unsupported include and changes nothing" do
      expect { accept(query: "?include=bogus") }.not_to(change { application.reload.status })
      expect(response).to have_http_status(:bad_request)
    end

    it "rejects an already accepted application without a second event" do
      application.update!(funding_eligibility: FundingEligibility::FUNDED_ELIGIBILITY_RESULT.to_s)
      accept

      expect { accept }.not_to(change { application.state_changes.count })
      expect(response).to have_http_status(:unprocessable_content)
    end

    it "rejects confirmed funding for an ineligible capped application" do
      application.update_columns(funding_eligibility: FundingEligibility::INELIGIBLE_SETTING.to_s, funded_place: false)

      expect { accept }.not_to(change { application.reload.attributes.slice("status", "funded_place") })
      expect(response).to have_http_status(:unprocessable_content)
    end

    it "returns 422 when funding confirmation is missing for a capped cohort" do
      accept(body: envelope)

      expect(response).to have_http_status(:unprocessable_content)
    end

    it "returns 422 for a malformed funding body" do
      accept(body: envelope({ funding: "yes" }))

      expect(response).to have_http_status(:unprocessable_content)
    end

    it "renders service errors in the V2 error format" do
      accept(body: envelope)

      expect(json["errors"]).to all(include("status" => "422", "title" => "Unprocessable entity", "detail" => be_a(String)))
    end

    it "returns 400 for a flat body" do
      accept(body: { funding: { confirmed: true } })

      expect([response.status, json["errors"].first["source"]]).to eq([400, { "parameter" => "data" }])
    end

    it "returns 400 for the wrong resource type" do
      accept(body: envelope({ funding: { confirmed: true } }, "teacher"))

      expect(response).to have_http_status(:bad_request)
    end

    it "returns 400 when attributes are missing" do
      accept(body: { data: { type: "application" } })

      expect(response).to have_http_status(:bad_request)
    end

    it "returns 400 when data is not an object" do
      accept(body: { data: "application" })

      expect(response).to have_http_status(:bad_request)
    end

    context "when the application changed provider" do
      include_context "with application which changed provider"

      it "forbids the former provider and records nothing" do
        expect { accept(lead_provider: old_lead_provider) }.not_to(change { application.state_changes.count })
        expect(response).to have_http_status(:forbidden)
      end
    end

    it "returns 404 for a never-assigned provider" do
      accept(lead_provider: create(:lead_provider))

      expect(response).to have_http_status(:not_found)
    end

    it "returns 404 for an unknown UUID" do
      accept(SecureRandom.uuid)

      expect(response).to have_http_status(:not_found)
    end
  end

  describe "PUT /api/v2/applications/:id/reject" do
    let(:params) { envelope({ status_reason: "rejected-by-provider" }) }

    it "rejects the application and exposes the reason" do
      reject

      expect(json["data"]["attributes"].slice("status", "status_reason"))
        .to eq("status" => "rejected", "status_reason" => "rejected-by-provider")
    end

    it "shows the reason on retrieval" do
      reject
      api_get("/api/v2/applications/#{application.ecf_id}", lead_provider: current_lead_provider)

      expect(json["data"]["attributes"]["status_reason"]).to eq("rejected-by-provider")
    end

    it "emails Application#email" do
      allow_any_instance_of(Application).to receive(:email).and_return("work@example.com")

      expect { reject }.to have_enqueued_mail(GenericMailer, :provider_rejected).with(
        params: hash_including(to: "work@example.com"), args: [],
      )
    end

    it "omits included without include" do
      reject

      expect(json).not_to have_key("included")
    end

    it "includes the linked teacher once" do
      reject(query: "?include=teacher")

      expect(json["included"].map { |r| r["type"] }).to eq(%w[teacher])
    end

    it "renders an unsupported reason in the V2 error format" do
      reject(body: envelope({ status_reason: "invalid_reason" }))

      expect(json["errors"]).to contain_exactly(
        include("status" => "422", "title" => "Unprocessable entity", "detail" => include("The reason is not valid")),
      )
    end

    it "renders service errors in the V2 error format" do
      reject
      reject

      expect(json["errors"]).to all(include("status" => "422", "title" => "Unprocessable entity"))
    end

    it "returns 400 for a flat body" do
      reject(body: { status_reason: "rejected-by-provider" })

      expect(response).to have_http_status(:bad_request)
    end

    it "returns 400 for the wrong resource type" do
      reject(body: envelope({ status_reason: "rejected-by-provider" }, "teacher"))

      expect(response).to have_http_status(:bad_request)
    end

    it "returns 400 for an unsupported include and changes nothing" do
      expect { reject(query: "?include=bogus") }.not_to(change { application.reload.status })
      expect(response).to have_http_status(:bad_request)
    end

    it "fails for an already rejected application with no second event or email" do
      reject

      expect { reject }.not_to(change { [application.state_changes.count, enqueued_jobs.size] })
      expect(response).to have_http_status(:unprocessable_content)
    end

    it "fails for an accepted application" do
      application.update_columns(status: "accepted")

      expect { reject }.not_to(change { application.reload.status })
      expect(response).to have_http_status(:unprocessable_content)
    end

    it "fails for a missing reason" do
      expect { reject(body: envelope) }.not_to(change { application.reload.status })
      expect(response).to have_http_status(:unprocessable_content)
    end

    it "fails for an unapproved reason" do
      expect { reject(body: envelope({ status_reason: "invalid-reason" })) }.not_to(change { application.reload.status })
      expect(response).to have_http_status(:unprocessable_content)
    end

    context "with refresh tokens" do
      let!(:trn_request) do
        application.teacher.update!(trn:)
        create(:trn_request, teacher: application.teacher, refresh_token: "token", refresh_token_updated_at: Time.current)
      end

      context "when the teacher has no TRN and no other pending application keep token if the application is reverted to pending" do
        let(:trn) { nil }

        it "keeps the refresh token" do
          reject

          expect(trn_request.reload.refresh_token).to eq("token")
        end
      end

      context "when the teacher has a TRN" do
        let(:trn) { "1234567" }

        it "keeps the refresh token" do
          reject

          expect(trn_request.reload.refresh_token).to eq("token")
        end
      end

      context "when the teacher has another pending application" do
        let(:trn) { nil }

        before { create(:application, teacher: application.teacher, course_cohort: create(:course_cohort, course: application.course, cohort: create(:cohort, :next)), lead_provider: current_lead_provider) }

        it "keeps the refresh token" do
          reject

          expect(trn_request.reload.refresh_token).to eq("token")
        end
      end
    end

    context "when the application changed provider" do
      include_context "with application which changed provider"

      it "forbids the former provider and records nothing" do
        expect { reject(lead_provider: old_lead_provider) }.not_to(change { application.state_changes.count })
        expect(response).to have_http_status(:forbidden)
      end
    end

    it "returns 404 for a never-assigned provider" do
      reject(lead_provider: create(:lead_provider))

      expect(response).to have_http_status(:not_found)
    end

    it "returns 404 for an unknown UUID" do
      reject(SecureRandom.uuid)

      expect(response).to have_http_status(:not_found)
    end
  end
end
