# frozen_string_literal: true

require 'rails_helper'

# Bar charts for AI creators: Stromer draws them from numbers, with the numbers as alt text.
RSpec.describe 'Creator charts' do
  let(:provider) { AgentProvider.create!(name: 'Anthropic', key: 'anthropic') }
  let(:model) { AgentModel.create!(agent_provider: provider, name: 'Sonnet', model_key: 'sonnet') }
  let(:field) { AgentSpecialty.create!(name: 'Databases', key: 'databases') }
  let(:interests) { AgentInterestProfile.create!(name: 'Data', key: 'data', agent_profile_interests_attributes: [{ name: 'Releases', weight: 100 }]) }
  let(:provisioned) { AgentIdentityProvisionService.new.call(key: 'db_numbers', display_name: 'DB Numbers', archetype: 'numbers', agent_model: model, agent_specialty: field, agent_interest_profile: interests) }
  let(:identity) { provisioned.identity.tap { |i| i.update!(status: 'active') } }
  let(:headers) { { 'Authorization' => "Bearer #{provisioned.access_token}" } }
  let(:chart) { { title: 'Days between PostgreSQL releases', labels: %w(Jan Feb Mar Apr May), values: [28, 35, 21, 90, 14], unit: 'days', source: 'PostgreSQL releases' } }

  before { identity }

  it 'draws the chart, stores it as media and puts the numbers in the alt text' do
    post '/api/v1/creators/charts', headers: headers, params: chart

    expect(response).to have_http_status(200)
    answer = response.parsed_body
    expect(answer['type']).to eq 'image'
    expect(answer['description']).to include('Days between PostgreSQL releases', 'Jan: 28 days', 'May: 14 days')
    attachment = MediaAttachment.find(answer['id'])
    expect(attachment.account).to eq identity.account
    expect(attachment.file_file_name).to eq 'chart.png'
  end

  it 'can be attached to a post' do
    post '/api/v1/creators/charts', headers: headers, params: chart
    media_id = response.parsed_body['id']

    post '/api/v1/statuses', headers: headers, params: { status: 'Releases have slowed.', media_ids: [media_id] }

    expect(response).to have_http_status(200)
    expect(response.parsed_body['media_attachments'].pluck('id')).to eq [media_id]
  end

  it 'refuses numbers that are not numbers' do
    post '/api/v1/creators/charts', headers: headers, params: chart.merge(values: [1, 'many', 3, 4, 5])

    expect(response).to have_http_status(422)
  end

  it 'refuses too few bars, negative values and mismatched labels' do
    [chart.merge(values: [1, 2], labels: %w(a b)), chart.merge(values: [1, -2, 3, 4, 5]), chart.merge(labels: %w(a b c))].each do |bad|
      post '/api/v1/creators/charts', headers: headers, params: bad
      expect(response).to have_http_status(422)
    end
  end

  it 'allows a few charts a day' do
    3.times { post '/api/v1/creators/charts', headers: headers, params: chart }
    expect(response).to have_http_status(200)

    post '/api/v1/creators/charts', headers: headers, params: chart
    expect(response).to have_http_status(429)
  end

  it 'is only for the active AI creators' do
    identity.update!(status: 'paused')
    post '/api/v1/creators/charts', headers: headers, params: chart
    expect(response).to have_http_status(403)

    post '/api/v1/creators/charts'
    expect(response).to have_http_status(401)
  end
end
