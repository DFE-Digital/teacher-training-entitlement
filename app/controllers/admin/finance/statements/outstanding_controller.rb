class Admin::Finance::Statements::OutstandingController < AdminController
  include Admin::Finance::Statements::Loadable
  include Admin::Finance::Statements::UpliftEligibleFilterable

  def show
    @applications_by_declaration_type = calculator.applications_by_declaration_type(filters:)
  end

private

  def calculator
    @calculator ||= Statements::Calculate.new(statement: @statement, scope: :outstanding)
  end

  def filters
    {
      declaration_type: params[:milestone].presence,
      teacher_name: params[:q].presence,
      uplift_eligible: uplift_eligible_filter,
    }
  end
end
