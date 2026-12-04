require "rails_helper"

RSpec.describe "API V2 application defer and resume endpoints", type: :request do
  include_context "with API V2 enabled"

  let(:current_lead_provider) { create(:lead_provider) }
  let(:application) { create(:application, :started, lead_provider: current_lead_provider) }
  let(:json) { JSON.parse(response.body) }

  def envelope(attributes = {}, type = "application")
    { data: { type:, attributes: } }
  end

  def defer(id = application.ecf_id, lead_provider: current_lead_provider, query: "", body: envelope({ status_reason: "other" }))
    api_put("/api/v2/applications/#{id}/defer#{query}", lead_provider:, params: body)
  end

  def resume(id = application.ecf_id, lead_provider: current_lead_provider, query: "", body: envelope({ term: "autumn", academic_year: resume_year }))
    api_put("/api/v2/applications/#{id}/resume#{query}", lead_provider:, params: body)
  end

  def declaration_dates
    application.declarations.reload.order(:id).pluck(:declaration_date)
  end

  describe "PUT /api/v2/applications/:id/defer" do
    it "defers the application and returns the resource" do
      defer

      expect([response.status, response.media_type, json["data"]["id"], json["data"]["attributes"]["status"]])
        .to eq([200, "application/vnd.api+json", application.ecf_id, "deferred"])
    end

    it "queues the deferral notification to the application email" do
      expect { defer }.to have_enqueued_mail(GenericMailer, :deferral_notification)
        .with(params: hash_including(to: application.email), args: [])
    end

    it "returns 422 for a missing reason and changes nothing" do
      expect { defer(body: envelope) }.not_to(change { application.reload.status })
      expect(response).to have_http_status(:unprocessable_content)
    end

    it "returns 422 for an invalid reason" do
      defer(body: envelope({ status_reason: "bored" }))

      expect(response).to have_http_status(:unprocessable_content)
    end

    it "rejects a repeat deferral without an extra event or email" do
      defer

      expect { defer }.not_to(change { application.state_changes.count })
      expect(response).to have_http_status(:unprocessable_content)
    end

    it "does not enqueue a second email on a repeat deferral" do
      defer

      expect { defer }.not_to have_enqueued_mail(GenericMailer, :deferral_notification)
    end

    it "shows the reason when the application is retrieved" do
      defer(body: envelope({ status_reason: "bereavement" }))
      api_get("/api/v2/applications/#{application.ecf_id}", lead_provider: current_lead_provider)

      expect(json["data"]["attributes"]["status_reason"]).to eq("bereavement")
    end

    it "leaves declaration dates unchanged when the deferral fails" do
      application.declarations.reload
      expect { defer(body: envelope) }.not_to(change { declaration_dates })
    end

    %i[rejected pending].each do |status|
      context "when the application is #{status}" do
        let(:application) { create(:application, status, lead_provider: current_lead_provider) }

        it "changes nothing" do
          expect { defer }.not_to(change { [application.reload.attributes, application.state_changes.count] })
          expect(response).to have_http_status(:unprocessable_content)
        end
      end
    end

    it "returns 400 for an unsupported include and changes nothing" do
      expect { defer(query: "?include=bogus") }.not_to(change { application.reload.status })
      expect(response).to have_http_status(:bad_request)
    end

    it "returns 400 for a flat body" do
      defer(body: { status_reason: "other" })

      expect(response).to have_http_status(:bad_request)
    end

    context "when the application changed provider" do
      include_context "with application which changed provider"

      it "forbids the former provider" do
        expect { defer(lead_provider: old_lead_provider) }.not_to(change { application.state_changes.count })
        expect(response).to have_http_status(:forbidden)
      end
    end

    it "returns 404 for a never-assigned provider" do
      defer(lead_provider: create(:lead_provider))

      expect(response).to have_http_status(:not_found)
    end
  end

  describe "PUT /api/v2/applications/:id/resume" do
    let!(:resume_cohort) do
      create(:course_cohort, course: application.course, lead_provider: current_lead_provider,
                             cohort: create(:cohort, :previous), training_starts_at: 1.day.ago.to_date)
    end
    let(:resume_year) { resume_cohort.academic_year }
    let(:application) { create(:application, :deferred, lead_provider: current_lead_provider) }

    it "resumes the application with the original course cohort" do
      original = application.course_cohort

      resume

      expect([response.status, json["data"]["attributes"]["status"], application.reload.course_cohort])
        .to eq([200, "started", original])
    end

    it "moves the training start date" do
      resume

      expect(application.reload.training_starts_at).to eq(resume_cohort.training_starts_at)
    end

    it "returns 422 when not deferred and changes nothing" do
      application.update_columns(status: Application::STARTED)

      expect { resume }.not_to(change { application.reload.attributes })
      expect(response).to have_http_status(:unprocessable_content)
    end

    it "returns 422 when no course cohort matches" do
      resume(body: envelope({ term: "spring", academic_year: resume_year }))

      expect(response).to have_http_status(:unprocessable_content)
    end

    it "returns 422 for a malformed term" do
      resume(body: envelope({ term: "winter", academic_year: resume_year }))

      expect(response).to have_http_status(:unprocessable_content)
      expect(response.body).to include("No course cohort found for the given term and academic_year")
    end

    it "returns 422 for a missing academic year" do
      resume(body: envelope({ term: "autumn" }))

      expect(response).to have_http_status(:unprocessable_content)
    end

    it "does not use another provider's course cohort" do
      resume_cohort.course_cohort_providers.destroy_all
      create(:course_cohort_provider, course_cohort: resume_cohort, lead_provider: create(:lead_provider))

      expect { resume }.not_to(change { application.reload.status })
      expect(response).to have_http_status(:unprocessable_content)
    end

    it "reports the lead provider not delivering the course cohort" do
      resume_cohort.course_cohort_providers.destroy_all

      resume

      expect(response.body).to include("lead_provider not delivering #{application.course.name} for #{resume_cohort.term_identifier} - #{resume_cohort.academic_year}")
    end

    it "does not use another course's course cohort" do
      other = create(:course, lead_provider: current_lead_provider).course_cohorts.first

      expect { resume(body: envelope({ term: "autumn", academic_year: other.academic_year })) }
        .not_to(change { application.reload.status })
      expect(response).to have_http_status(:unprocessable_content)
    end

    it "includes the original contract with its canonical id and term" do
      original = application.course_cohort

      resume(query: "?include=contract")

      expect(json["included"].first).to include(
        "id" => original.ecf_id,
        "attributes" => hash_including("academic_year" => original.academic_year, "term" => original.term_identifier),
      )
    end

    it "keeps declaration offsets relative to the new training start date" do
      milestone = application.declarations.first.milestone
      resume

      expect(milestone.acceptance_window_start_date_for(training_starts_at: application.reload.training_starts_at))
        .to eq(milestone.acceptance_window_start_date_for(training_starts_at: resume_cohort.training_starts_at))
    end

    it "leaves declaration dates unchanged on resume" do
      expect { resume }.not_to(change { declaration_dates })
    end

    it "leaves declaration dates unchanged when the resume fails" do
      expect { resume(body: envelope({ term: "spring", academic_year: resume_year })) }
        .not_to(change { declaration_dates })
    end

    it "returns 404 for a never-assigned provider" do
      resume(lead_provider: create(:lead_provider))

      expect(response).to have_http_status(:not_found)
    end

    it "returns 400 for an unsupported include and changes nothing" do
      expect { resume(query: "?include=bogus") }.not_to(change { application.reload.status })
      expect(response).to have_http_status(:bad_request)
    end

    it "keeps the contract related link" do
      resume

      expect(json["data"]["relationships"]["contract"]["links"]["related"])
        .to match(%r{\A/api/v2/contracts/.+\?application_id=})
    end

    context "when the application changed provider" do
      include_context "with application which changed provider"

      it "forbids the former provider" do
        expect { resume(lead_provider: old_lead_provider) }.not_to(change { application.reload.status })
        expect(response).to have_http_status(:forbidden)
      end
    end
  end
end
