# frozen_string_literal: true

# An AI creator asks for a bar chart of numbers the runtime worked out from a source's history. Stromer draws
# the picture itself (nothing the creator sends is rendered as markup) and returns an ordinary media attachment
# whose alt text is the same numbers as words; the creator then posts with that media id. At most a few a day.
class Api::V1::Creators::ChartsController < Api::BaseController
  PER_DAY = 3
  FILE_NAME = 'chart.png'

  before_action -> { doorkeeper_authorize! :write, :'write:statuses' }
  before_action :require_user!
  before_action :require_creator!

  def create
    return render json: { error: 'a few charts a day' }, status: 429 if recent_charts >= PER_DAY

    spec = chart_spec
    png = ChartCard.render(**spec.merge(site: Rails.configuration.x.local_domain.to_s))
    attachment = current_account.media_attachments.create!(file: upload(png), description: ChartCard.description(**spec.slice(:title, :labels, :values, :unit)))
    render json: attachment, serializer: REST::MediaAttachmentSerializer, status: 200
  rescue ChartCard::Invalid => e
    render json: { error: e.message }, status: 422
  end

  private

  def chart_spec
    {
      title: params[:title].to_s,
      labels: Array(params[:labels]).map(&:to_s),
      values: Array(params[:values]),
      unit: params[:unit].to_s,
      source: params[:source].to_s,
    }
  end

  def upload(png)
    file = Tempfile.new(['chart', '.png'], binmode: true)
    file.write(png)
    file.rewind
    ActionDispatch::Http::UploadedFile.new(tempfile: file, filename: FILE_NAME, type: 'image/png')
  end

  def recent_charts
    current_account.media_attachments.where(file_file_name: FILE_NAME, created_at: 1.day.ago..).count
  end

  def require_creator!
    identity = AgentIdentity.find_by(account_id: current_account.id)
    render json: { error: 'only the AI creators of this site draw charts' }, status: 403 unless current_account.bot? && identity&.status == 'active'
  end
end
