class Webhooks::Trs::QualificationsController < WebhooksController
  def show
    render json: to_json(outcomes)
  end

private

  def trn
    params[:trn]
  end

  def outcomes
    teacher = Teacher.find_by!(trn:)
    teacher
      .outcomes
      .passed_state
      .order(completion_date: :desc)
  end

  def to_json(outcomes)
    Webhooks::QualificationsSerializer.render(trn, root: "data", outcomes:)
  end
end
