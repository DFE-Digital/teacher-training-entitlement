module Helpers
  module Declarations
    def started_received(application:, statement:, milestone:)
      application.update!(status: Application::STARTED)
      create(
        :declaration, :eligible, :started,
        application:,
        statement:,
        milestone:,
        lead_provider: statement.lead_provider,
        **::Declarations::Value.new(application:, milestone:).attributes
      )
    end

    def completed_received(application:, statement:, milestone:)
      application.update!(status: Application::COMPLETED)
      create(
        :declaration, :eligible, :completed,
        application:,
        statement:,
        milestone:,
        lead_provider: statement.lead_provider,
        **::Declarations::Value.new(application:, milestone:).attributes
      )
    end

    def clawback_received(application, milestone:)
      declaration = application.declarations.find_by(milestone:)
      declaration.clawback!
    end
  end
end
