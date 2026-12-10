class Crons::EnqueueTokenRefreshesJob < CronJob
  include Sentry::Cron::MonitorCheckIns

  self.cron_expression = "0 * * * *"

  sentry_monitor_check_ins slug: "enqueue-token-refreshes"

  def perform
    TrnRequest.requiring_token_refresh.find_each do |trn_request|
      RefreshTeacherTokenJob.perform_later(trn_request)
    end
  end
end
