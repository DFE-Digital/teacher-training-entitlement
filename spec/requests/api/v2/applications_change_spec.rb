require "rails_helper"

RSpec.describe "API V2 application change endpoint", type: :request do
  include_context "with API V2 enabled"

  let(:current_lead_provider) { create(:lead_provider) }
  let(:application) { create(:application, :accepted, :eligible_for_funding, lead_provider: current_lead_provider) }
  let(:json) { JSON.parse(response.body) }

  def envelope(attributes = {}, type = "application")
    { data: { type:, attributes: } }
  end

  def put_change(attribute, body, id: application.ecf_id, lead_provider: current_lead_provider, query: "")
    api_put("/api/v2/applications/#{id}/change/#{attribute}#{query}", lead_provider:, params: body)
  end

  def change_funding(confirmed: false, **)
    put_change("funding", envelope({ funding: { confirmed: } }), **)
  end

  describe "PUT /api/v2/applications/:id/change/funding" do
    before { application.update_columns(funded_place: true) }

    it "changes the funded place and returns the resource" do
      change_funding

      expect([response.status, response.media_type, json["data"]["id"], application.reload.funded_place])
        .to eq([200, "application/vnd.api+json", application.ecf_id, false])
    end

    it "does not rewrite eligibility or uplift" do
      expect { change_funding }.not_to(change { application.reload.attributes.slice("funding_eligibility", "targeted_delivery_funding_eligibility", "employment_type") })
    end

    it "includes the contract with the application context" do
      change_funding(query: "?include=contract")

      expect(json["included"].first).to include("id" => application.course_cohort.ecf_id, "type" => "contract")
    end

    it "links the contract with the application id" do
      change_funding(query: "?include=contract")

      expect(json.dig("data", "relationships", "contract", "links", "related")).to end_with("?application_id=#{application.ecf_id}")
    end

    it "returns 422 for a missing confirmation and changes nothing" do
      expect { put_change("funding", envelope({ funding: {} })) }.not_to(change { application.reload.funded_place })
      expect(response).to have_http_status(:unprocessable_content)
    end

    it "returns 422 for a non-accepted application" do
      application.update_columns(status: Application::PENDING)

      change_funding(confirmed: true)

      expect(response).to have_http_status(:unprocessable_content)
    end

    it "returns 422 when the cohort has no funding cap" do
      application.cohort.update!(funding_cap: false)

      expect { change_funding(confirmed: true) }.not_to(change { application.reload.attributes })
      expect(response).to have_http_status(:unprocessable_content)
    end

    context "with blocking declarations" do
      let(:application) { create(:application, :started, :eligible_for_funding, lead_provider: current_lead_provider) }

      it "refuses the change" do
        application.update_columns(funded_place: true)

        expect { change_funding }.not_to(change { application.reload.funded_place })
        expect(response).to have_http_status(:unprocessable_content)
      end
    end

    it "returns 400 for an unsupported include and changes nothing" do
      expect { change_funding(query: "?include=bogus") }.not_to(change { application.reload.funded_place })
      expect(response).to have_http_status(:bad_request)
    end

    it "returns 400 for a flat body" do
      put_change("funding", { funding: { confirmed: false } })

      expect(response).to have_http_status(:bad_request)
    end

    it "does not create application events" do
      expect { change_funding }.not_to(change { application.state_changes.count })
    end

    context "when the application changed provider" do
      include_context "with application which changed provider"

      it "forbids the former provider" do
        expect { change_funding(lead_provider: old_lead_provider) }.not_to(change { application.reload.funded_place })
        expect(response).to have_http_status(:forbidden)
      end
    end

    it "returns 404 for a never-assigned provider" do
      change_funding(lead_provider: create(:lead_provider))

      expect(response).to have_http_status(:not_found)
    end
  end

  describe "PUT /api/v2/applications/:id/change/contract" do
    let(:current_cohort) { application.course_cohort.cohort }
    let(:same_year_cohort) do
      month = current_cohort.registration_starts_at.month == 1 ? 6 : 1
      create(:cohort, start_year: current_cohort.start_year,
                      registration_starts_at: Date.new(current_cohort.registration_starts_at.year, month, 1))
    end
    let!(:target) do
      create(:course_cohort, course: application.course, cohort: same_year_cohort, lead_provider: current_lead_provider,
                             term_identifier: "spring", training_starts_at: 1.year.from_now.to_date)
    end

    before { application.course_cohort.update_columns(term_identifier: "autumn") }

    it "changes the contract without changing course or provider" do
      expect { put_change("contract", envelope({ term: "spring" })) }
        .not_to(change { [application.reload.course, application.lead_provider] })
      expect([response.status, application.course_cohort]).to eq([200, target])
    end

    it "includes the new contract linked with the application id" do
      put_change("contract", envelope({ term: "spring" }), query: "?include=contract")

      expect(json["included"].first).to include("id" => target.ecf_id, "type" => "contract")
      expect(json.dig("data", "relationships", "contract", "links", "related")).to end_with("?application_id=#{application.ecf_id}")
    end

    it "ignores a supplied academic year" do
      put_change("contract", envelope({ term: "spring", academic_year: "1999" }))

      expect([response.status, application.reload.course_cohort]).to eq([200, target])
    end

    it "returns 422 when no contract matches" do
      expect { put_change("contract", envelope({ term: "summer" })) }.not_to(change { application.reload.course_cohort })
      expect(response).to have_http_status(:unprocessable_content)
    end

    it "returns 422 for a malformed term" do
      put_change("contract", envelope({ term: "winter" }))

      expect(response).to have_http_status(:unprocessable_content)
    end

    it "returns 422 when the term only exists in a different academic year" do
      target.update!(cohort: create(:cohort, :next), academic_year: create(:cohort, :next).start_year)

      expect { put_change("contract", envelope({ term: "spring" })) }.not_to(change { application.reload.course_cohort })
      expect(response).to have_http_status(:unprocessable_content)
    end

    it "does not use a contract the provider does not deliver" do
      target.course_cohort_providers.destroy_all

      expect { put_change("contract", envelope({ term: "spring" })) }.not_to(change { application.reload.course_cohort })
      expect(response).to have_http_status(:unprocessable_content)
    end

    context "with declarations" do
      let(:application) { create(:application, :started, lead_provider: current_lead_provider) }

      it "refuses the change" do
        expect { put_change("contract", envelope({ term: "spring" })) }.not_to(change { application.reload.course_cohort })
        expect(response).to have_http_status(:unprocessable_content)
      end
    end

    it "returns 400 for an unsupported include and changes nothing" do
      expect { put_change("contract", envelope({ term: "spring" }), query: "?include=bogus") }
        .not_to(change { application.reload.course_cohort })
      expect(response).to have_http_status(:bad_request)
    end

    context "when the application changed provider" do
      include_context "with application which changed provider"

      it "forbids the former provider" do
        put_change("contract", envelope({ term: "spring" }), lead_provider: old_lead_provider)

        expect(response).to have_http_status(:forbidden)
      end
    end
  end

  describe "PUT /api/v2/applications/:id/change/unknown" do
    it "returns 422 and changes nothing" do
      expect { put_change("status", envelope({ status: "started" })) }.not_to(change { application.reload.attributes })
      expect(response).to have_http_status(:unprocessable_content)
      expect(response.body).to include("status cannot be changed")
    end
  end
end
