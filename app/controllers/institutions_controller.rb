class InstitutionsController < PublicPagesController
  def index
    institutions = Institution.open.search(params[:name])

    render(json: InstitutionSerializer.render(institutions))
  end
end
