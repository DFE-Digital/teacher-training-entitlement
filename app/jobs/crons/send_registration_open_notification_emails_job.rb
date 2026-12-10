class Crons::SendRegistrationOpenNotificationEmailsJob < CronJob
  include Sentry::Cron::MonitorCheckIns

  self.cron_expression = "0 6 * * *"

  sentry_monitor_check_ins slug: "send-registration-open-notification-emails"

  def perform
    RegistrationPeriod.where(registration_starts_at: Time.zone.yesterday).find_each do |cohort|
      eligible_applications(cohort).find_each do |application|
        next if already_notified?(application, cohort)

        GenericMailer.with(
          to: application.teacher.email,
          full_name: application.teacher.full_name,
          course_name: application.course.name,
          next_course_start_date: cohort.registration_starts_at.to_fs(:govuk),
          deferral_date: application.deferred_at.to_fs(:govuk_date_only),
          ecf_id: application.ecf_id,
          cohort_id: cohort.id,
          course_id: application.course.id,
        ).registration_open_notification.deliver_later
      end
    end
  end

private

  def eligible_applications(cohort)
    Application
      .deferred_status
      .joins(:course_cohort)
      .where(course_cohorts: { course_id: cohort.course_cohorts.select(:course_id) })
      .includes(:teacher, course_cohort: :course)
  end

  def already_notified?(application, cohort)
    application.notifications
               .where(event: "registration_open_notification")
               .where("metadata->>'cohort_id' = ?", cohort.id.to_s)
               .where("metadata->>'course_id' = ?", application.course.id.to_s)
               .exists?
  end
end
