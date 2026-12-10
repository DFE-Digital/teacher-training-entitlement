class Admin::CohortsController < AdminController
  before_action :require_super_admin, except: %i[index show]
  before_action :cohort, only: %i[show edit update destroy]

  def index
    @pagy, @cohorts = pagy(RegistrationPeriod.order_by_latest)
  end

  def show; end

  def new
    @cohort = RegistrationPeriod.new
    render :form
  end

  def create
    @cohort = RegistrationPeriod.new(cohort_params)
    if @cohort.save
      flash[:success] = "Registration period created"
      redirect_to action: :index
    else
      render :form, status: :unprocessable_content
    end
  end

  def edit
    render :form
  end

  def update
    if @cohort.update(cohort_params)
      flash[:success] = "Registration period updated"
      redirect_to admin_cohort_path(@cohort)
    else
      render :form, status: :unprocessable_content
    end
  end

  def destroy
    if params[:confirm].present?
      @cohort.destroy!
      flash[:success] = "Registration period deleted"
      redirect_to action: :index
    else
      render :destroy
    end
  end

private

  def cohort_params
    params.require(:cohort).permit(
      :registration_starts_at,
      :registration_ends_at,
      :funding_cap,
      :start_year,
      :description,
    )
  end

  def cohort
    @cohort ||= RegistrationPeriod.find(params[:id])
  end
end
