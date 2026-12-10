namespace :tad_requests do
  desc "Generate TAD request for Autumn 2024 for SENCO"

  task autumn_2024_senco: :environment do
    cohort = RegistrationPeriod.find_by!(identifier: "2024-April")

    File.open("tmp/autumn_2024_senco.csv", "w") do |f|
      exporter = Exporters::TadSencoDataRequest.new(cohort:, file: f)
      exporter.call
    end
  end
end
