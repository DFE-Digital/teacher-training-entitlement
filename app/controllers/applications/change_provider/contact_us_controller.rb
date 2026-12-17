module Applications
  module ChangeProvider
    class ContactUsController < ::Applications::ApplicationsController
      before_action :ensure_application_is_accepted

      def index; end

    private

      def ensure_application_is_accepted
        redirect_to applications_path and return unless application

        redirect_to application_path(application.ecf_id) unless application.accepted_status?
      end
    end
  end
end
