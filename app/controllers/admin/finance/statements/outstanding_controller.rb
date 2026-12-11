class Admin::Finance::Statements::OutstandingController < AdminController
  before_action :set_statement

  def show
    @applications_by_declaration_type = calculator.applications_by_declaration_type(filters:)
  end

private

  def calculator
    @calculator ||= Statements::Calculate.new(statement: @statement, scope: :outstanding)
  end

  def set_statement
    @statement = Statement
                   .includes(
                     :declarations,
                     :milestones,
                     course_cohorts: %i[course milestones],
                   )
                   .find(params[:id])
  end

  def filters
    {
      declaration_type: params[:milestone].presence,
      teacher_name: params[:q].presence,
      uplift_eligible: uplift_eligible_filter,
    }
  end

  def uplift_eligible_filter
    case params[:uplift_eligible].to_s.downcase
    when "yes" then true
    when "no" then false
    end
  end
end
