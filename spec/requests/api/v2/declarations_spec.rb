require "rails_helper"

RSpec.describe "API V2 declarations endpoints", type: :request do
  include_context "with API V2 enabled"

  let(:current_lead_provider) { create(:lead_provider) }
  let(:course_cohort) { create(:course_cohort, lead_provider: current_lead_provider) }
  let(:application) { create(:application, status: Application::STARTED, course_cohort:, lead_provider: current_lead_provider) }
  let!(:declaration) { create(:declaration, :eligible, application:, lead_provider: current_lead_provider) }
  let(:json) { JSON.parse(response.body) }
  let(:ids) { json["data"].map { _1["id"] } }

  def another_application
    create(:application, status: Application::STARTED, course_cohort:, lead_provider: current_lead_provider)
  end

  def partner
    create(:delivery_partner, lead_providers: { course_cohort.cohort => current_lead_provider })
  end

  def envelope(attributes = {})
    { data: { type: "declaration", attributes: } }
  end

  describe "GET /api/v2/declarations" do
    it "lists the declaration with its attributes and relationships" do
      api_get("/api/v2/declarations", lead_provider: current_lead_provider)

      expect(json["data"].first).to include(
        "id" => declaration.ecf_id,
        "type" => "declaration",
        "attributes" => include("declaration_type" => "started", "status" => "eligible", "has_passed" => nil),
        "relationships" => include(
          "application" => include("data" => { "id" => application.ecf_id, "type" => "application" }),
          "statement" => include("data" => { "id" => declaration.statement.ecf_id, "type" => "statement" }),
          "delivery_partners" => include("data" => [{ "id" => declaration.delivery_partner.ecf_id, "type" => "delivery_partner" }]),
        ),
      )
    end

    it "omits included without an include" do
      api_get("/api/v2/declarations", lead_provider: current_lead_provider)

      expect(json).not_to have_key("included")
    end

    it "includes the application and partners once per type and id" do
      create(:declaration, :eligible, application:, lead_provider: current_lead_provider, declaration_type: Milestone::COMPLETED, delivery_partner: declaration.delivery_partner)

      api_get("/api/v2/declarations?include=application,delivery_partners", lead_provider: current_lead_provider)

      expect(json["included"].map { [_1["type"], _1["id"]] })
        .to contain_exactly(["application", application.ecf_id], ["delivery_partner", declaration.delivery_partner.ecf_id])
    end

    it "rejects nested and unsupported includes" do
      api_get("/api/v2/declarations?include=application.teacher", lead_provider: current_lead_provider)

      expect(response).to have_http_status(:bad_request)
    end

    it "does not list other providers' declarations" do
      create(:declaration, :eligible)

      api_get("/api/v2/declarations", lead_provider: current_lead_provider)

      expect(ids).to eq([declaration.ecf_id])
    end

    it "filters by application" do
      other_application = another_application
      create(:declaration, :eligible, application: other_application, lead_provider: current_lead_provider)

      api_get("/api/v2/declarations?filter[application_id]=#{application.ecf_id}", lead_provider: current_lead_provider)

      expect(ids).to eq([declaration.ecf_id])
    end

    it "filters by statement" do
      other = create(:declaration, :eligible, application: another_application, lead_provider: current_lead_provider)
      other.update!(statement: create(:statement, :next_output_fee, lead_provider: current_lead_provider))

      api_get("/api/v2/declarations?filter[statement_id]=#{other.statement.ecf_id}", lead_provider: current_lead_provider)

      expect(ids).to eq([other.ecf_id])
    end

    it "filters by status" do
      create(:declaration, :submitted, application: another_application, lead_provider: current_lead_provider)

      api_get("/api/v2/declarations?filter[status]=eligible", lead_provider: current_lead_provider)

      expect(ids).to eq([declaration.ecf_id])
    end

    it "returns an empty list when nothing matches" do
      api_get("/api/v2/declarations?filter[application_id]=#{SecureRandom.uuid}", lead_provider: current_lead_provider)

      expect(json["data"]).to eq([])
    end

    it "filters by awaiting-clawback status" do
      api_get("/api/v2/declarations?filter[status]=awaiting-clawback", lead_provider: current_lead_provider)

      expect(response).to have_http_status(:ok)
    end

    it "rejects an unknown status" do
      api_get("/api/v2/declarations?filter[status]=bogus", lead_provider: current_lead_provider)

      expect(response).to have_http_status(:bad_request)
    end

    it "rejects a malformed application filter" do
      api_get("/api/v2/declarations?filter[application_id]=nope", lead_provider: current_lead_provider)

      expect(response).to have_http_status(:bad_request)
    end

    it "rejects an unsupported filter" do
      api_get("/api/v2/declarations?filter[course]=x", lead_provider: current_lead_provider)

      expect(response).to have_http_status(:bad_request)
    end

    it "paginates with cursor links" do
      create(:declaration, :eligible, application: another_application, lead_provider: current_lead_provider)

      api_get("/api/v2/declarations?page[size]=1", lead_provider: current_lead_provider)

      expect([json["data"].size, json["links"]["next"]]).to match([1, be_present])
    end

    it "rejects an invalid token" do
      api_get("/api/v2/declarations", token: "wrong")

      expect(response).to have_http_status(:unauthorized)
    end

    it "keeps the query count flat as declarations grow" do
      api_get("/api/v2/declarations?include=application,statement,delivery_partners", lead_provider: current_lead_provider)
      3.times { create(:declaration, :eligible, application: another_application, lead_provider: current_lead_provider, delivery_partner: partner) }

      queries = 0
      counter = ->(*, payload) { queries += 1 unless %w[SCHEMA TRANSACTION].include?(payload[:name]) || payload[:cached] }
      ActiveSupport::Notifications.subscribed(counter, "sql.active_record") do
        api_get("/api/v2/declarations?include=application,statement,delivery_partners", lead_provider: current_lead_provider)
      end

      expect(queries).to be < 45
    end

    context "with a transferred declaration" do
      let(:other_provider) { create(:lead_provider) }
      let!(:transferred) { create(:declaration, :eligible, application:, lead_provider: other_provider, declaration_type: Milestone::COMPLETED) }

      it "hides it when the visibility flag is off" do
        allow(Feature).to receive(:lp_transferred_declarations_visibility?).and_return(false)
        api_get("/api/v2/declarations", lead_provider: current_lead_provider)

        expect(ids).not_to include(transferred.ecf_id)
      end

      it "shows it when the visibility flag is on" do
        allow(Feature).to receive(:lp_transferred_declarations_visibility?).and_return(true)
        api_get("/api/v2/declarations", lead_provider: current_lead_provider)

        expect(ids).to include(transferred.ecf_id)
      end
    end

    context "with a partner whose partnership was archived after the declaration" do
      before { declaration.delivery_partner.delivery_partnerships.each(&:archive!) }

      it "still links and includes the partner" do
        api_get("/api/v2/declarations?include=delivery_partners", lead_provider: current_lead_provider)

        expect(json["included"].map { _1["id"] }).to eq([declaration.delivery_partner.ecf_id])
      end
    end
  end

  describe "GET /api/v2/declarations/:id" do
    it "matches the list entry" do
      api_get("/api/v2/declarations", lead_provider: current_lead_provider)
      listed = JSON.parse(response.body)["data"].first
      api_get("/api/v2/declarations/#{declaration.ecf_id}", lead_provider: current_lead_provider)

      expect(json["data"]).to eq(listed)
    end

    it "links a paid declaration to its clawback and back" do
      paid = create(:declaration, :paid, application:, lead_provider: current_lead_provider, declaration_type: Milestone::COMPLETED)
      paid.clawback!

      api_get("/api/v2/declarations/#{paid.ecf_id}?include=clawback_declaration", lead_provider: current_lead_provider)

      expect(json.dig("data", "relationships", "clawback_declaration", "data", "id")).to eq(paid.clawback_declaration.ecf_id)
      expect(json["included"].first.dig("relationships", "paid_declaration", "data", "id")).to eq(paid.ecf_id)
    end

    it "returns null links when none exist" do
      api_get("/api/v2/declarations/#{declaration.ecf_id}", lead_provider: current_lead_provider)

      expect(json.dig("data", "relationships").values_at("clawback_declaration", "paid_declaration").map { _1["data"] }).to eq([nil, nil])
    end

    it "returns 404 for an unknown id" do
      api_get("/api/v2/declarations/#{SecureRandom.uuid}", lead_provider: current_lead_provider)

      expect(response).to have_http_status(:not_found)
    end

    it "returns 404 for an out-of-scope declaration" do
      api_get("/api/v2/declarations/#{create(:declaration, :eligible).ecf_id}", lead_provider: current_lead_provider)

      expect(response).to have_http_status(:not_found)
    end

    it "rejects collection parameters" do
      api_get("/api/v2/declarations/#{declaration.ecf_id}?filter[status]=eligible", lead_provider: current_lead_provider)

      expect(response).to have_http_status(:bad_request)
    end
  end

  describe "PUT /api/v2/declarations/:id/void" do
    def void(id = declaration.ecf_id, body: envelope(reason: "declaration_error"), query: "")
      api_put("/api/v2/declarations/#{id}/void#{query}", lead_provider: current_lead_provider, params: body)
    end

    it "voids the declaration and rolls the application back" do
      void

      expect([response.status, json.dig("data", "attributes", "status"), declaration.reload.state, application.reload.status])
        .to eq([200, "voided", "voided", "accepted"])
    end

    %w[declaration_error duplicate].each do |reason|
      it "accepts the #{reason} reason" do
        void(body: envelope(reason:))

        expect(response).to have_http_status(:ok)
      end
    end

    it "requires a reason without voiding" do
      void(body: envelope)

      expect([response.status, declaration.reload.state]).to eq([422, "eligible"])
    end

    it "rejects an unlisted reason without voiding" do
      void(body: envelope(reason: "Submitted in error"))

      expect([response.status, declaration.reload.state]).to eq([422, "eligible"])
    end

    it "uses the clawback strategy for a paid declaration and shows the reversal once" do
      paid = create(:declaration, :paid, application: another_application, lead_provider: current_lead_provider)

      expect { void(paid.ecf_id, query: "?include=clawback_declaration") }.to change(ClawbackDeclaration, :count).by(1)
      expect(json["included"].map { _1["id"] }).to eq([paid.reload.clawback_declaration.ecf_id])
    end

    it "persists the reason on the voided declaration" do
      void

      expect(declaration.reload.state_reason).to eq("declaration_error")
    end

    it "persists the reason on the clawback and leaves the paid declaration unchanged" do
      paid = create(:declaration, :paid, application: another_application, lead_provider: current_lead_provider)
      void(paid.ecf_id, body: envelope(reason: "duplicate"))
      paid.reload

      expect([paid.state, paid.state_reason, paid.clawback_declaration.state_reason]).to eq(["paid", nil, "duplicate"])
    end

    it "does not void twice" do
      void

      expect { void }.not_to change(PaperTrail::Version, :count)
      expect(response).to have_http_status(:unprocessable_content)
    end

    it "rejects an invalid reason without voiding" do
      void(body: envelope(reason: ""))

      expect([response.status, declaration.reload.state]).to eq([422, "eligible"])
    end

    it "rejects an unsupported include before voiding" do
      void(query: "?include=bogus")

      expect([response.status, declaration.reload.state]).to eq([400, "eligible"])
    end

    it "rejects a malformed body" do
      void(body: { reason: "x" })

      expect(response).to have_http_status(:bad_request)
    end

    it "refuses another provider's declaration" do
      allow(Feature).to receive(:lp_transferred_declarations_visibility?).and_return(true)
      other = create(:declaration, :eligible, application:, lead_provider: create(:lead_provider), declaration_type: Milestone::COMPLETED)

      void(other.ecf_id)

      expect([response.status, other.reload.state]).to eq([403, "eligible"])
    end

    it "refuses to void a clawback declaration" do
      paid = create(:declaration, :paid, application:, lead_provider: current_lead_provider, declaration_type: Milestone::COMPLETED)
      paid.clawback!

      expect { void(paid.clawback_declaration.ecf_id) }.not_to(change { paid.reload.clawback_declaration.state })
      expect(response).to have_http_status(:unprocessable_content)
    end

    it "voids when the partner's partnership is archived" do
      declaration.delivery_partner.delivery_partnerships.each(&:archive!)

      void

      expect([response.status, json.dig("data", "attributes", "status")]).to eq([200, "voided"])
    end
  end

  describe "PUT /api/v2/declarations/:id/change-delivery-partners" do
    def change_partners(partners, id = declaration.ecf_id, query: "")
      api_put("/api/v2/declarations/#{id}/change-delivery-partners#{query}", lead_provider: current_lead_provider, params: envelope(delivery_partners: partners))
    end

    let(:primary) { partner }
    let(:secondary) { partner }

    it "replaces the selected partners in order" do
      change_partners([primary.ecf_id, secondary.ecf_id], query: "?include=delivery_partners")

      expect(declaration.reload.delivery_partners).to eq([primary, secondary])
      expect(json.dig("data", "relationships", "delivery_partners", "data").map { _1["id"] }).to eq([primary.ecf_id, secondary.ecf_id])
      expect(json["included"].map { _1["id"] }).to contain_exactly(primary.ecf_id, secondary.ecf_id)
    end

    it "drops the secondary when only one is given" do
      change_partners([primary.ecf_id])

      expect(declaration.reload.delivery_partners).to eq([primary])
    end

    it "does not alter the statement or application status" do
      expect { change_partners([primary.ecf_id]) }.not_to(change { [declaration.reload.statement_id, declaration.value, application.reload.status] })
    end

    it "rejects an empty list and keeps the old partners" do
      original = declaration.delivery_partners

      change_partners([])

      expect([response.status, declaration.reload.delivery_partners]).to eq([422, original])
    end

    it "rejects duplicates" do
      change_partners([primary.ecf_id, primary.ecf_id])

      expect(response).to have_http_status(:unprocessable_content)
    end

    it "rejects a non-list" do
      change_partners("abc")

      expect(response).to have_http_status(:unprocessable_content)
    end

    it "rejects a partner unavailable to the provider with no partial change" do
      original = declaration.delivery_partners
      unavailable = create(:delivery_partner)

      change_partners([unavailable.ecf_id])

      expect([response.status, declaration.reload.delivery_partners]).to eq([422, original])
    end

    it "rejects a partner whose partnership is archived and changes nothing" do
      original = declaration.delivery_partners
      primary.delivery_partnerships.each(&:archive!)

      change_partners([primary.ecf_id])

      expect([response.status, declaration.reload.delivery_partners]).to eq([422, original])
    end

    it "rejects changing the partners of a clawback declaration" do
      paid = create(:declaration, :paid, application:, lead_provider: current_lead_provider, declaration_type: Milestone::COMPLETED)
      paid.clawback!
      clawback = paid.clawback_declaration

      change_partners([primary.ecf_id], clawback.ecf_id)

      expect([response.status, clawback.reload.delivery_partners]).to eq([422, clawback.delivery_partners])
    end

    it "refuses another provider's declaration" do
      allow(Feature).to receive(:lp_transferred_declarations_visibility?).and_return(true)
      other = create(:declaration, :eligible, application:, lead_provider: create(:lead_provider), declaration_type: Milestone::COMPLETED)

      change_partners([primary.ecf_id], other.ecf_id)

      expect(response).to have_http_status(:forbidden)
    end

    it "rejects an unsupported include" do
      change_partners([primary.ecf_id], query: "?include=a.b")

      expect(response).to have_http_status(:bad_request)
    end

    it "does not expose a misspelled route" do
      api_put("/api/v2/declarations/#{declaration.ecf_id}/change-delivery-partner", lead_provider: current_lead_provider, params: envelope)

      expect(response).to have_http_status(:not_found)
    end
  end
end
