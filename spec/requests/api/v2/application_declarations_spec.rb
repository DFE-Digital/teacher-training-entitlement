require "rails_helper"

RSpec.describe "API V2 application declarations endpoint", type: :request do
  include_context "with API V2 enabled"

  let(:current_lead_provider) { create(:lead_provider) }
  let(:course_cohort) { create(:course_cohort, lead_provider: current_lead_provider) }
  let!(:application) { create(:application, :accepted, course_cohort:, lead_provider: current_lead_provider) }
  let(:partner) { create(:delivery_partner, lead_providers: { course_cohort.cohort => current_lead_provider }) }
  let(:other_partner) { create(:delivery_partner, lead_providers: { course_cohort.cohort => current_lead_provider }) }
  let(:json) { JSON.parse(response.body) }

  def window_time(type, app = application)
    course_milestone(course_cohort.course, type).acceptance_window_start_date_for(training_starts_at: app.training_starts_at).to_time + 1.hour
  end

  def envelope(attributes = {}, type = "declaration")
    { data: { type:, attributes: } }
  end

  def post_declaration(type, body, id: application.ecf_id, lead_provider: current_lead_provider, query: "")
    api_post("/api/v2/applications/#{id}/declarations/#{type}#{query}", lead_provider:, params: body)
  end

  def declare_started(partners: [partner.ecf_id], **)
    post_declaration("started", envelope({ delivery_partners: partners }), **)
  end

  describe "POST /api/v2/applications/:id/declarations/started" do
    before { travel_to(window_time(:started)) }

    it "creates the declaration and starts the application" do
      expect { declare_started }.to change(Declaration, :count).by(1)

      expect([response.status, response.media_type, application.reload.status, json.dig("data", "type"), json.dig("data", "attributes", "declaration_type")])
        .to eq([201, "application/vnd.api+json", "started", "declaration", "started"])
    end

    it "derives the declaration date from the request time" do
      declare_started

      expect(Declaration.last.declaration_date).to be_within(1.second).of(Time.current)
    end

    it "records both partners in order" do
      declare_started(partners: [partner.ecf_id, other_partner.ecf_id])

      expect(Declaration.last.delivery_partners).to eq([partner, other_partner])
    end

    it "omits included without an include" do
      declare_started

      expect(json).not_to have_key("included")
    end

    it "includes the application and partners once" do
      declare_started(query: "?include=application,delivery_partners")

      expect(json["included"].map { [_1["type"], _1["id"]] })
        .to contain_exactly(["application", application.ecf_id], ["delivery_partner", partner.ecf_id])
    end

    it "rejects a duplicate started declaration" do
      declare_started

      expect { declare_started }.not_to change(Declaration, :count)
      expect(response).to have_http_status(:unprocessable_content)
    end

    it "rejects a missing primary partner" do
      expect { declare_started(partners: []) }.not_to change(Declaration, :count)
      expect(response).to have_http_status(:unprocessable_content)
    end

    it "rejects an unknown partner" do
      expect { declare_started(partners: [SecureRandom.uuid]) }.not_to change(Declaration, :count)
      expect(response).to have_http_status(:unprocessable_content)
    end

    it "rejects more than two partners" do
      partners = [partner, other_partner, create(:delivery_partner)].map(&:ecf_id)

      expect { declare_started(partners:) }.not_to change(Declaration, :count)
      expect(response).to have_http_status(:unprocessable_content)
    end

    it "rejects duplicate partner ids" do
      expect { declare_started(partners: [partner.ecf_id, partner.ecf_id]) }.not_to change(Declaration, :count)
      expect(response).to have_http_status(:unprocessable_content)
    end

    it "rejects a partner that is not a list of ids" do
      expect { declare_started(partners: { id: partner.ecf_id }) }.not_to change(Declaration, :count)
      expect(response).to have_http_status(:unprocessable_content)
    end

    it "rejects a partner whose partnership is archived" do
      DeliveryPartnership.find_by!(delivery_partner: partner, lead_provider: current_lead_provider).archive!

      expect { declare_started }.not_to change(Declaration, :count)
      expect(response).to have_http_status(:unprocessable_content)
    end

    it "rejects has_passed on a started declaration" do
      expect { post_declaration("started", envelope({ delivery_partners: [partner.ecf_id], has_passed: true })) }
        .not_to change(Declaration, :count)
      expect(response).to have_http_status(:unprocessable_content)
    end

    it "returns 400 for an unsupported include before creating" do
      expect { declare_started(query: "?include=teacher") }.not_to change(Declaration, :count)
      expect(response).to have_http_status(:bad_request)
    end

    it "returns 400 for a nested include before creating" do
      expect { declare_started(query: "?include=application.teacher") }.not_to change(Declaration, :count)
      expect(response).to have_http_status(:bad_request)
    end

    it "returns 400 for a wrong resource type" do
      expect { post_declaration("started", envelope({ delivery_partners: [partner.ecf_id] }, "application")) }
        .not_to change(Declaration, :count)
      expect(response).to have_http_status(:bad_request)
    end

    it "returns 404 for another provider's application" do
      expect { declare_started(lead_provider: create(:lead_provider)) }.not_to change(Declaration, :count)
      expect(response).to have_http_status(:not_found)
    end

    it "returns 403 for a former provider" do
      application.application_lead_providers.update_all(current: false)

      expect { declare_started }.not_to change(Declaration, :count)
      expect(response).to have_http_status(:forbidden)
    end
  end

  describe "POST /api/v2/applications/:id/declarations/completed" do
    let!(:application) { create(:application, :started, course_cohort:, lead_provider: current_lead_provider) }

    before { travel_to(window_time(:completed)) }

    def declare_completed(has_passed: true, **)
      post_declaration("completed", envelope({ delivery_partners: [partner.ecf_id], has_passed: }), **)
    end

    it "creates the declaration, outcome and completes the application" do
      expect { declare_completed }.to change(ParticipantOutcome, :count).by(1)

      expect([response.status, application.reload.status, json.dig("data", "attributes", "has_passed")])
        .to eq([201, "completed", true])
    end

    it "records a failed outcome" do
      declare_completed(has_passed: false)

      expect(ParticipantOutcome.last.state).to eq("failed")
    end

    it "accepts the string \"true\"" do
      expect { declare_completed(has_passed: "true") }.to change(ParticipantOutcome, :count).by(1)
    end

    [nil, "yes", 1, "", []].each do |value|
      it "rejects has_passed #{value.inspect} with a clear 422" do
        expect { declare_completed(has_passed: value) }.not_to(change { [Declaration.count, ParticipantOutcome.count] })
        expect([response.status, json["errors"].to_s]).to match([422, /has_passed attribute must be true or false/])
      end
    end

    it "rejects a missing result without side effects" do
      expect { post_declaration("completed", envelope({ delivery_partners: [partner.ecf_id] })) }
        .not_to(change { [Declaration.count, ParticipantOutcome.count] })
      expect(response).to have_http_status(:unprocessable_content)
    end
  end

  describe "POST /api/v2/applications/:id/declarations/retained-N" do
    let!(:application) { create(:application, :started, course_cohort:, lead_provider: current_lead_provider) }

    before do
      %w[retained-1 retained-2].each do |type|
        create(:milestone, course: course_cohort.course, declaration_type: type, acceptance_window_start_offset: 0, acceptance_window_end_offset: 1)
      end

      travel_to(window_time(:"retained-1"))
    end

    def declare_retained(type = "retained-1", **)
      post_declaration(type, envelope({ delivery_partners: [partner.ecf_id] }), **)
    end

    it "records the retained milestone without completing" do
      declare_retained

      expect([response.status, json.dig("data", "attributes", "declaration_type"), application.reload.status])
        .to eq([201, "retained-1", "started"])
    end

    it "records retained-2 when requested" do
      declare_retained
      travel_to(window_time(:"retained-2")) { declare_retained("retained-2") }

      expect(json.dig("data", "attributes", "declaration_type")).to eq("retained-2")
    end

    it "rejects a retained declaration for a non-started application" do
      accepted = create(:application, :accepted, course_cohort:, lead_provider: current_lead_provider)

      expect { declare_retained(id: accepted.ecf_id) }.not_to change(Declaration, :count)
      expect(response).to have_http_status(:unprocessable_content)
    end

    it "does not route the generic retained type" do
      expect { declare_retained("retained") }.not_to change(Declaration, :count)
      expect(response).to have_http_status(:not_found)
    end
  end

  describe "delivery partner availability" do
    let(:message) { "The entered '#/delivery_partner_id' is not from your list of confirmed Delivery Partners for the Cohort" }
    let(:partnership) { DeliveryPartnership.find_by!(delivery_partner: partner, lead_provider: current_lead_provider) }

    before { travel_to(window_time(:started)) }

    def expect_unavailable
      expect { declare_started }.not_to change(Declaration, :count)
      expect([response.status, json["errors"].pluck("detail")]).to eq([422, [message]])
    end

    it "rejects an archived partner" do
      partnership.archive!
      expect_unavailable
    end

    it "rejects a partner of another course" do
      partnership.update!(course: create(:course))
      expect_unavailable
    end

    it "rejects a partner of another lead provider" do
      partnership.update!(lead_provider: create(:lead_provider))
      expect_unavailable
    end
  end

  it "does not route unknown declaration types" do
    post_declaration("bogus", envelope)

    expect(response).to have_http_status(:not_found)
  end
end
