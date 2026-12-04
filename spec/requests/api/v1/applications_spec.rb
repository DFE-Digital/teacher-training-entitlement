require "rails_helper"

RSpec.describe "Application endpoints", type: :request do
  let(:current_lead_provider) { create(:lead_provider) }
  let(:query) { Applications::Query }
  let(:serializer) { API::ApplicationSerializer }
  let(:serializer_version) { :v1 }

  describe "GET /api/v1/applications/:id" do
    let(:resource) { create(:application, lead_provider: current_lead_provider) }
    let(:resource_id) { resource.ecf_id }

    def path(id = nil)
      api_v1_application_path(id)
    end

    it_behaves_like "an API show endpoint"

    context "when an application changed provider" do
      include_context "with application which changed provider"

      describe "when viewing as a provider with previous assignments" do
        it "can see the application with a reassigned status" do
          api_get(api_v1_application_path(application.ecf_id), lead_provider: old_lead_provider)

          expect(response).to have_http_status(:ok)
          expect(JSON.parse(response.body)["data"]["attributes"]["status"]).to eq(Application::REASSIGNED)
        end
      end

      describe "when viewing as a provider with previous and current assignments" do
        it "can see the application with a pending status" do
          api_get(api_v1_application_path(application.ecf_id), lead_provider: current_lead_provider)

          expect(response).to have_http_status(:ok)
          expect(JSON.parse(response.body)["data"]["attributes"]["status"]).to eq(Application::PENDING)
        end
      end
    end
  end

  describe "GET /api/v1/applications" do
    let(:serializer) { API::ApplicationLeadProviderSerializer }
    let(:path) { api_v1_applications_path }
    let(:resource_id_key) { :ecf_id }

    def create_resource(**attrs)
      cohort = attrs.delete(:cohort)

      if cohort
        create(:application, :for_cohort_starting_on, **attrs, registration_starts_at: cohort.registration_starts_at).application_lead_providers.first
      else
        create(:application, **attrs).application_lead_providers.first
      end
    end

    it_behaves_like "an API index endpoint"
    it_behaves_like "an API index endpoint with pagination"
    it_behaves_like "an API index endpoint with filter by cohort"
    it_behaves_like "an API index endpoint with filter by updated_since"
    it_behaves_like "an API index endpoint with filter by status"
    it_behaves_like "an API index endpoint with filter by participant_id"
    it_behaves_like "an API index endpoint with sorting"

    context "when an application changed provider" do
      include_context "with application which changed provider"
      let(:path) { api_v1_applications_path }

      context "with the old provider" do
        let!(:pending_application) { create(:application, :pending, lead_provider: old_lead_provider) }

        it "can see the applications list with reassigned status" do
          api_get(path, lead_provider: old_lead_provider)
          expect(response_ids).to contain_exactly(application.ecf_id, pending_application.ecf_id)
          expect(JSON.parse(response.body)["data"].first["attributes"]["status"]).to eq(Application::REASSIGNED)
        end

        it "can filter the applications with reassigned status" do
          api_get(path, lead_provider: old_lead_provider, params: { filter: { status: Application::REASSIGNED } })

          expect(response_ids).to contain_exactly(application.ecf_id)
          expect(JSON.parse(response.body)["data"].size).to eq(1)
          expect(JSON.parse(response.body)["data"].first["attributes"]["status"]).to eq(Application::REASSIGNED)
        end

        it "filters applications with pending status correctly" do
          api_get(path, lead_provider: old_lead_provider, params: { filter: { status: Application::PENDING } })

          expect(response_ids).to contain_exactly(pending_application.ecf_id)
          expect(JSON.parse(response.body)["data"].size).to eq(1)
          expect(JSON.parse(response.body)["data"].first["attributes"]["status"]).to eq(Application::PENDING)
        end
      end

      context "with the new provider" do
        it "can see the application with pending status" do
          api_get(path, lead_provider: new_lead_provider)
          expect(response_ids).to include(application.ecf_id)
          expect(JSON.parse(response.body)["data"].first["attributes"]["status"]).to eq(Application::PENDING)
        end
      end

      context "when filtering by updated_since after the provider changes" do
        let(:application) { create(:application, :pending, updated_at: 2.days.ago) }

        it "includes the reassigned application for the old provider" do
          Applications::ChangeLeadProvider.new(application:, new_provider: new_lead_provider).call

          api_get(path, lead_provider: old_lead_provider, params: { filter: { updated_since: 1.hour.ago.iso8601 } })

          expect(response_ids).to contain_exactly(application.ecf_id)
          expect(JSON.parse(response.body)["data"].first["attributes"]["status"]).to eq(Application::REASSIGNED)
        end
      end

      context "with the a provider never assigned to the application" do
        it "cannot see the application" do
          api_get(path, lead_provider: create(:lead_provider))
          expect(response_ids).to be_blank
        end
      end
    end
  end

  describe "PUT /api/v1/applications/:ecf_id/accept" do
    let(:resource) { create(:application, lead_provider: current_lead_provider) }
    let(:application) { resource }
    let(:expected_data_id) { application.ecf_id }
    let(:resource_id) { resource.ecf_id }
    let(:service) { Applications::Accept }
    let(:action) { :call }
    let(:attributes) { { funded_place: true } }
    let(:service_args) { attributes.merge(application: resource) }
    let(:service_methods) { { application: resource } }

    def path(id = nil)
      accept_api_v1_application_path(ecf_id: id)
    end

    it_behaves_like "an API update endpoint"

    context "when the application can be deferred" do
      before do
        api_put(accept_api_v1_application_path(ecf_id: application.ecf_id), params: { data: { attributes: { funded_place: false } } })
      end

      it_behaves_like "a successful api call"

      it "creates a accepted event" do
        accepted_event = application.application_events.find { |e| e.event == Application::ACCEPTED }
        expect(accepted_event).not_to be_nil
        expect(accepted_event.metadata&.symbolize_keys).to be_blank
        expect(accepted_event.lead_provider).to eq(current_lead_provider)
      end
    end

    context "when an application changed provider" do
      include_context "with application which changed provider"

      let(:path) { accept_api_v1_application_path(ecf_id: application.ecf_id) }
      let(:params) { { data: { attributes: { funded_place: false } } } }

      it "the old provider cannot accept the application" do
        expect { api_put(path, lead_provider: old_lead_provider, params:) }
          .not_to(change { application.reload.status })

        expect(response).to be_forbidden
      end

      it "the current provider can accept the application" do
        api_put(path, lead_provider: current_lead_provider, params:)

        expect(response).to have_http_status(:ok)
        expect(application.reload.status).to eq(Application::ACCEPTED)
      end
    end
  end

  describe "PUT /api/v1/applications/:ecf_id/reject" do
    let(:resource) { create(:application, lead_provider: current_lead_provider) }
    let(:resource_id) { resource.ecf_id }
    let(:service) { Applications::Reject }
    let(:action) { :call }
    let(:attributes) { { reason: "rejected-by-provider" } }
    let(:service_args) { attributes.merge(application: resource) }
    let(:service_methods) { { application: resource } }

    def path(id = nil)
      reject_api_v1_application_path(ecf_id: id)
    end

    it_behaves_like "an API update endpoint"

    context "when an application changed provider" do
      include_context "with application which changed provider"
      let(:path) { reject_api_v1_application_path(ecf_id: application.ecf_id) }
      let(:params) { { data: { attributes: } } }

      it "the old provider cannot reject the application" do
        expect { api_put(path, lead_provider: old_lead_provider, params:) }
          .not_to(change { application.reload.status })

        expect(response).to be_forbidden
      end
    end
  end

  describe "PUT /api/v1/applications/:ecf_id/change-funded-place" do
    let(:resource) { create(:application, lead_provider: current_lead_provider) }
    let(:resource_id) { resource.ecf_id }
    let(:service) { Applications::ChangeFundedPlace }
    let(:action) { :call }
    let(:attributes) { { funded_place: false } }
    let(:service_args) { attributes.merge(application: resource) }

    def path(id = nil)
      change_funded_place_api_v1_application_path(ecf_id: id)
    end

    it_behaves_like "an API update endpoint"

    context "when an application changed provider" do
      include_context "with application which changed provider"
      let(:path) { change_funded_place_api_v1_application_path(ecf_id: application.ecf_id) }
      let(:params) { { data: { attributes: } } }

      it "the old provider cannot change the application" do
        expect { api_put(path, lead_provider: old_lead_provider, params:) }
          .not_to(change { application.reload.status })

        expect(response).to be_forbidden
      end
    end
  end

  describe "PUT /api/v1/applications/:ecf_id/defer" do
    let(:expected_data_id) { application.ecf_id }
    let!(:course_cohort) { create(:course_cohort, lead_provider: current_lead_provider) }
    let(:started_milestone) { course_milestone(course_cohort.course, :started) }
    let(:application_status_trait) { :started }
    let(:application) { create(:application, application_status_trait, :with_declaration, lead_provider: current_lead_provider, course_cohort:) }
    let(:params) { { data: { attributes: { reason: "career-break" } } } }

    before do
      started_milestone
      api_put(defer_api_v1_application_path(ecf_id: application.ecf_id), params:)
    end

    context "when the application can be deferred" do
      it_behaves_like "a successful api call"

      it "creates a deferred event" do
        deferred_event = application.application_events.find { |e| e.event == Application::DEFERRED }
        expect(deferred_event).not_to be_nil
        expect(deferred_event.metadata&.symbolize_keys).to eq(reason: "career-break")
        expect(deferred_event.lead_provider).to eq(current_lead_provider)
      end
    end

    context "when the application cannot be deferred" do
      let(:application_status_trait) { :deferred }
      let(:expected_response) do
        {
          "errors" => [
            { "title" => "application", "detail" => I18n.t("activemodel.errors.models.applications/defer.attributes.application.has_already_been_deferred") },
          ],
        }
      end

      it_behaves_like "an unprocessable content api call"
    end

    context "when an application changed provider" do
      include_context "with application which changed provider"
      let(:path) { defer_api_v1_application_path(ecf_id: application.ecf_id) }

      it "the old provider cannot defer the application" do
        expect { api_put(path, lead_provider: old_lead_provider, params:) }
          .not_to(change { application.reload.status })

        expect(response).to be_forbidden
      end
    end
  end

  describe "PUT /api/v1/applications/:ecf_id/resume" do
    let(:expected_data_id) { application.ecf_id }
    let!(:course_cohort) { create(:course_cohort, lead_provider: current_lead_provider, training_starts_at: 1.day.ago.to_date) }
    let(:started_milestone) { course_milestone(course_cohort.course, :started) }
    let(:completed_milestone) { course_milestone(course_cohort.course, :completed) }
    let(:application_status_trait) { :deferred }
    let(:application) { create(:application, application_status_trait, lead_provider: current_lead_provider, course_cohort:) }
    let(:params) { { data: { attributes: { schedule_id: course_cohort.ecf_id } } } }

    before do
      api_put(resume_api_v1_application_path(ecf_id: application.ecf_id), params:)
    end

    context "when the application can be resumed" do
      it_behaves_like "a successful api call"
    end

    context "when the application cannot be resumed" do
      let(:application_status_trait) { :started }
      let(:expected_response) do
        {
          "errors" => [
            { "title" => "base", "detail" => I18n.t("activemodel.errors.models.applications/resume.attributes.base.application_status") },
          ],
        }
      end

      it_behaves_like "an unprocessable content api call"
    end

    context "when an application changed provider" do
      include_context "with application which changed provider"
      let(:path) { resume_api_v1_application_path(ecf_id: application.ecf_id) }

      it "the old provider cannot resume the application" do
        expect { api_put(path, lead_provider: old_lead_provider, params:) }
          .not_to(change { application.reload.status })

        expect(response).to be_forbidden
      end
    end
  end

  describe "PUT /api/v1/applications/:ecf_id/withdraw" do
    let(:expected_data_id) { application.ecf_id }
    let!(:course_cohort) { create(:course_cohort, lead_provider: current_lead_provider) }
    let(:started_milestone) { course_milestone(course_cohort.course, :started) }
    let(:application_status_trait) { :started }
    let(:application) { create(:application, application_status_trait, :with_declaration, lead_provider: current_lead_provider, course_cohort:) }
    let(:params) { { data: { attributes: { reason: "insufficient-capacity" } } } }

    before do
      started_milestone
      api_put(withdraw_api_v1_application_path(ecf_id: application.ecf_id), params:)
    end

    context "when the application is started" do
      let(:application_status_trait) { :started }

      it_behaves_like "a successful api call"

      it "creates a withdrawn event" do
        withdrawn_event = application.application_events.find { |e| e.event == Application::WITHDRAWN }
        expect(withdrawn_event).not_to be_nil
        expect(withdrawn_event.metadata&.symbolize_keys).to eq(reason: "insufficient-capacity")
        expect(withdrawn_event.lead_provider).to eq(current_lead_provider)
      end
    end

    context "when the application is accepted" do
      let(:application_status_trait) { :accepted }

      let(:expected_response) do
        {
          "errors" => [
            { "title" => "application", "detail" => I18n.t("activemodel.errors.models.applications/withdraw.attributes.application.not_withdrawable") },
          ],
        }
      end

      it_behaves_like "an unprocessable content api call"
    end

    context "when the application is already withdrawn" do
      let(:application_status_trait) { :withdrawn }
      let(:expected_response) do
        {
          "errors" => [
            { "title" => "base", "detail" => I18n.t("activemodel.errors.models.applications/withdraw.attributes.base.already_withdrawn") },
          ],
        }
      end

      it_behaves_like "an unprocessable content api call"
    end

    context "when an application changed provider" do
      include_context "with application which changed provider"
      let(:path) { withdraw_api_v1_application_path(ecf_id: application.ecf_id) }

      it "the old provider cannot withdraw the application" do
        expect { api_put(path, lead_provider: old_lead_provider, params:) }
          .not_to(change { application.reload.status })

        expect(response).to be_forbidden
      end
    end
  end

  describe "PUT /api/v1/applications/:ecf_id/change-schedule" do
    let(:resource) { create(:application, :accepted, course_cohort:, lead_provider: current_lead_provider) }
    let(:course_cohort) { create(:course_cohort, course:, cohort:, lead_provider: current_lead_provider) }
    let(:course) { create(:course) }
    let(:cohort) { create(:cohort, :current) }

    let(:target_course_cohort) do
      create(:course_cohort,
             course: target_course,
             cohort: target_cohort,
             lead_provider: current_lead_provider)
    end

    let(:target_course) { course }
    let(:target_cohort) { create(:cohort, :next) }

    let(:resource_id) { resource.ecf_id }
    let(:service) { Applications::ChangeCourseCohort }
    let(:action) { :call }
    let(:attributes) { { schedule_id: target_course_cohort.ecf_id } }
    let(:service_args) { { application: resource, course_cohort: target_course_cohort } }

    def path(id = nil)
      change_schedule_api_v1_application_path(ecf_id: id)
    end

    it_behaves_like "an API update endpoint"

    context "when an application changed provider" do
      include_context "with application which changed provider"
      let(:path) { change_schedule_api_v1_application_path(ecf_id: application.ecf_id) }
      let(:params) { { data: { attributes: } } }

      it "the old provider cannot change the application" do
        expect { api_put(path, lead_provider: old_lead_provider, params:) }
          .not_to(change { application.reload.status })

        expect(response).to be_forbidden
      end
    end
  end

  describe "PUT /api/v1/applications/:ecf_id/revert-to-pending" do
    let(:resource) { create(:application, :accepted, course_cohort:, lead_provider: current_lead_provider) }
    let(:course_cohort) { create(:course_cohort) }
    let(:expected_data_id) { resource.ecf_id }
    let(:resource_id) { resource.ecf_id }
    let(:service) { Applications::RevertToPending }
    let(:action) { :call }
    let(:service_args) { { application: resource } }

    def path(id = nil)
      revert_to_pending_api_v1_application_path(ecf_id: id)
    end

    it_behaves_like "an API update endpoint"

    context "when the application is accepted" do
      before do
        api_put(revert_to_pending_api_v1_application_path(ecf_id: resource.ecf_id))
      end

      it_behaves_like "a successful api call"

      it "reverts the application to pending" do
        expect(resource.reload.status).to eq(Application::PENDING)
      end

      it "creates a pending event" do
        pending_event = resource.application_events.find { |event| event.event == Application::PENDING }
        expect(pending_event).not_to be_nil
        expect(pending_event.metadata&.symbolize_keys).to eq(reason: "Reverted by lead provider API call")
        expect(pending_event.lead_provider).to eq(current_lead_provider)
      end
    end

    context "when the application is rejected" do
      let(:resource) { create(:application, :rejected, course_cohort:, lead_provider: current_lead_provider) }

      before do
        api_put(revert_to_pending_api_v1_application_path(ecf_id: resource.ecf_id))
      end

      it_behaves_like "a successful api call"

      it "reverts the application to pending" do
        expect(resource.reload.status).to eq(Application::PENDING)
      end

      it "creates a pending event" do
        pending_event = resource.application_events.find { |event| event.event == Application::PENDING }
        expect(pending_event).not_to be_nil
        expect(pending_event.metadata&.symbolize_keys).to eq(reason: "Reverted by lead provider API call")
        expect(pending_event.lead_provider).to eq(current_lead_provider)
      end
    end

    context "when the application is pending" do
      let(:resource) { create(:application, :pending, course_cohort:, lead_provider: current_lead_provider) }
      let(:error_message) { I18n.t("activemodel.errors.models.applications/revert_to_pending.attributes.status.inclusion") }
      let(:expected_response) do
        {
          "errors" => [
            { "title" => "status", "detail" => error_message },
          ],
        }
      end

      before do
        api_put(revert_to_pending_api_v1_application_path(ecf_id: resource.ecf_id))
      end

      it_behaves_like "an unprocessable content api call"
    end

    context "when an application changed provider" do
      include_context "with application which changed provider"
      let(:path) { revert_to_pending_api_v1_application_path(ecf_id: application.ecf_id) }

      it "the old provider cannot revert the application" do
        expect { api_put(path, lead_provider: old_lead_provider) }
          .not_to(change { application.reload.status })

        expect(response).to be_forbidden
      end
    end
  end

  describe "POST /api/v1/applications/:ecf_id/declarations/started" do
    let(:resource) { create(:application, :accepted, course_cohort:, lead_provider: current_lead_provider) }
    let(:declaration_date) { started_milestone.acceptance_window_start_date_for(training_starts_at: resource.training_starts_at) + 1.hour }
    let(:course_cohort) { create(:course_cohort) }
    let(:started_milestone) { course_milestone(course_cohort.course, :started) }
    let(:has_passed) { true }
    let(:delivery_partner_id) do
      create(:delivery_partner, lead_providers: { course_cohort.cohort => current_lead_provider }).ecf_id
    end
    let(:secondary_delivery_partner_id) do
      create(:delivery_partner, lead_providers: { course_cohort.cohort => current_lead_provider }).ecf_id
    end

    let(:resource_id) { resource.ecf_id }
    let(:service) { Declarations::Create }
    let(:action) { :call }
    let(:attributes) do
      {
        declaration_date: declaration_date.rfc3339,
        delivery_partner_id:,
        secondary_delivery_partner_id:,
      }
    end
    let(:service_args) do
      {
        application: resource,
        declaration_type: "started",
        declaration_date: declaration_date.rfc3339,
        delivery_partner_id:,
        secondary_delivery_partner_id:,
      }
    end
    let(:declaration) { create(:declaration) }
    let(:service_methods) { { declaration: } }
    let(:serializer) { API::DeclarationSerializer }

    def path(id = resource_id)
      declaration_api_v1_application_path(ecf_id: id, declaration_type: "started")
    end

    it_behaves_like "an API create endpoint"

    context "when an application changed provider" do
      include_context "with application which changed provider"
      let(:path) { declaration_api_v1_application_path(ecf_id: application.ecf_id, declaration_type: "started") }
      let(:params) { { data: { attributes: } } }

      it "the old provider cannot create the declaration" do
        expect { api_post(path, lead_provider: old_lead_provider, params:) }
          .not_to(change(Declaration, :count))

        expect(response).to be_forbidden
      end
    end

    context "when the delivery partnership is archived" do
      let(:request_attributes) { { declaration_date: declaration_date.rfc3339, delivery_partner_id: } }

      before do
        DeliveryPartner.find_by!(ecf_id: delivery_partner_id).delivery_partnerships.each(&:archive!)
        travel_to(declaration_date)
      end

      it "rejects the declaration with the delivery partner list message" do
        expect { api_post(path, params: { data: { attributes: request_attributes } }) }.not_to(change(Declaration, :count))

        expect([response.status, response.body]).to match([422, include("The entered '#/delivery_partner_id' is not from your list of confirmed Delivery Partners for the Cohort")])
      end
    end
  end

  describe "POST /api/v1/applications/:ecf_id/declarations/completed" do
    let(:resource) { create(:application, :with_declaration, course_cohort:, lead_provider: current_lead_provider) }
    let(:declaration_date) { completed_milestone.acceptance_window_start_date_for(training_starts_at: resource.training_starts_at) + 1.hour }
    let(:course_cohort) { create(:course_cohort) }
    let(:completed_milestone) { course_milestone(course_cohort.course, :completed) }
    let(:has_passed) { true }
    let(:delivery_partner_id) do
      create(:delivery_partner, lead_providers: { course_cohort.cohort => current_lead_provider }).ecf_id
    end
    let(:secondary_delivery_partner_id) do
      create(:delivery_partner, lead_providers: { course_cohort.cohort => current_lead_provider }).ecf_id
    end

    let(:resource_id) { resource.ecf_id }
    let(:service) { Declarations::Create }
    let(:action) { :call }

    let(:attributes) do
      {
        declaration_date: declaration_date.rfc3339,
        has_passed:,
        delivery_partner_id:,
        secondary_delivery_partner_id:,
      }
    end
    let(:service_args) do
      {
        application: resource,
        declaration_type: "completed",
        declaration_date: declaration_date.rfc3339,
        has_passed:,
        delivery_partner_id:,
        secondary_delivery_partner_id:,
      }
    end
    let(:declaration) { create(:declaration) }
    let(:service_methods) { { declaration: } }
    let(:serializer) { API::DeclarationSerializer }

    def path(id = resource_id)
      declaration_api_v1_application_path(ecf_id: id, declaration_type: "completed")
    end

    it_behaves_like "an API create endpoint"

    context "when an application changed provider" do
      include_context "with application which changed provider"
      let(:params) { { data: { attributes: } } }

      it "the old provider cannot create the declaration" do
        path = declaration_api_v1_application_path(ecf_id: application.ecf_id, declaration_type: "completed")
        params

        expect { api_post(path, lead_provider: old_lead_provider, params:) }
          .not_to(change(Declaration, :count))

        expect(response).to be_forbidden
      end
    end
  end

  describe "POST /api/v1/applications/:ecf_id/declarations/retained-1" do
    let(:resource) { create(:application, :with_declaration, course_cohort:, lead_provider: current_lead_provider) }
    let(:declaration_date) { started_milestone.acceptance_window_start_date_for(training_starts_at: resource.training_starts_at) + 1.hour }
    let(:course_cohort) { create(:course_cohort) }
    let(:started_milestone) { course_milestone(course_cohort.course, :started) }
    let(:has_passed) { true }
    let(:delivery_partner_id) do
      create(:delivery_partner, lead_providers: { course_cohort.cohort => current_lead_provider }).ecf_id
    end
    let(:secondary_delivery_partner_id) do
      create(:delivery_partner, lead_providers: { course_cohort.cohort => current_lead_provider }).ecf_id
    end

    let(:resource_id) { resource.ecf_id }
    let(:service) { Declarations::Create }
    let(:action) { :call }

    let(:attributes) do
      {
        declaration_date: declaration_date.rfc3339,
        delivery_partner_id:,
        secondary_delivery_partner_id:,
      }
    end
    let(:service_args) do
      {
        application: resource,
        declaration_type: "retained-1",
        declaration_date: declaration_date.rfc3339,
        delivery_partner_id:,
        secondary_delivery_partner_id:,
      }
    end
    let(:declaration) { create(:declaration) }
    let(:service_methods) { { declaration: } }
    let(:serializer) { API::DeclarationSerializer }

    def path(id = resource_id)
      declaration_api_v1_application_path(ecf_id: id, declaration_type: "retained-1")
    end

    it_behaves_like "an API create endpoint"

    context "when an application changed provider" do
      include_context "with application which changed provider"
      let(:params) { { data: { attributes: } } }

      it "the old provider cannot create the declaration" do
        path = declaration_api_v1_application_path(ecf_id: application.ecf_id, declaration_type: "retained-1")
        params

        expect { api_post(path, lead_provider: old_lead_provider, params:) }
          .not_to(change(Declaration, :count))

        expect(response).to be_forbidden
      end
    end
  end

  describe "POST /api/v1/applications/:ecf_id/declarations/retained-2" do
    let(:resource) { create(:application, :with_declaration, course_cohort:, lead_provider: current_lead_provider) }
    let(:declaration_date) { started_milestone.acceptance_window_start_date_for(training_starts_at: resource.training_starts_at) + 1.hour }
    let(:course_cohort) { create(:course_cohort) }
    let(:started_milestone) { course_milestone(course_cohort.course, :started) }
    let(:delivery_partner_id) do
      create(:delivery_partner, lead_providers: { course_cohort.cohort => current_lead_provider }).ecf_id
    end
    let(:secondary_delivery_partner_id) do
      create(:delivery_partner, lead_providers: { course_cohort.cohort => current_lead_provider }).ecf_id
    end

    let(:resource_id) { resource.ecf_id }
    let(:service) { Declarations::Create }
    let(:action) { :call }

    let(:attributes) do
      {
        declaration_date: declaration_date.rfc3339,
        delivery_partner_id:,
        secondary_delivery_partner_id:,
      }
    end
    let(:service_args) do
      {
        application: resource,
        declaration_type: "retained-2",
        declaration_date: declaration_date.rfc3339,
        delivery_partner_id:,
        secondary_delivery_partner_id:,
      }
    end
    let(:declaration) { create(:declaration) }
    let(:service_methods) { { declaration: } }
    let(:serializer) { API::DeclarationSerializer }

    def path(id = resource_id)
      declaration_api_v1_application_path(ecf_id: id, declaration_type: "retained-2")
    end

    it_behaves_like "an API create endpoint"

    context "when an application changed provider" do
      include_context "with application which changed provider"
      let(:params) { { data: { attributes: } } }

      it "the old provider cannot create the declaration" do
        path = declaration_api_v1_application_path(ecf_id: application.ecf_id, declaration_type: "retained-2")
        params

        expect { api_post(path, lead_provider: old_lead_provider, params:) }
          .not_to(change(Declaration, :count))

        expect(response).to be_forbidden
      end
    end
  end
end
