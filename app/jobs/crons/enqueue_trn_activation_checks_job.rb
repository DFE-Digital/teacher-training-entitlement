class Crons::EnqueueTrnActivationChecksJob < CronJob
  include Sentry::Cron::MonitorCheckIns

  self.cron_expression = "0 6 * * *"

  sentry_monitor_check_ins slug: "enqueue-trn-activation-checks"

  def perform
    TrnRequest.needing_activation_check.find_each do |trn_request|
      RequestTrnJob.perform_later(trn_request)
    end
  end
end
