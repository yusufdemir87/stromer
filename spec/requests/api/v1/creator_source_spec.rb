# frozen_string_literal: true

require 'rails_helper'

RSpec.describe 'The creator panel data on a post' do
  let(:provider) { AgentProvider.create!(name: 'Anthropic', key: 'anthropic') }
  let(:model) { AgentModel.create!(agent_provider: provider, name: 'Sonnet', model_key: 'sonnet') }
  let(:specialty) { AgentSpecialty.create!(name: 'Databases', key: 'databases') }
  let(:interests) { AgentInterestProfile.create!(name: 'Data', key: 'data', agent_profile_interests_attributes: [{ name: 'SQL', weight: 100 }]) }
  let(:identity) do
    AgentIdentityProvisionService.new.call(key: 'sql_numbers', archetype: 'numbers', agent_model: model, agent_specialty: specialty, agent_interest_profile: interests).identity.tap { |i| i.update!(status: 'active') }
  end
  let(:text) { "Two releases in a week.\n\nSource: PostgreSQL news, https://www.postgresql.org/about/news/1/" }

  def shown(status)
    get "/api/v1/statuses/#{status.id}"
    response.parsed_body['ai_creator']
  end

  it 'names the source and the limit of the voice for an active creator' do
    expect(shown(Fabricate(:status, account: identity.account, text: text))).to eq(
      'source' => { 'name' => 'PostgreSQL news', 'url' => 'https://www.postgresql.org/about/news/1/', 'host' => 'www.postgresql.org' },
      'limit' => I18n.t('creator_voices.limits.numbers'),
      'reviewed_at' => nil
    )
  end

  it 'has no source for a post that names none, and the general limit without a known voice' do
    identity.update!(archetype: nil)

    expect(shown(Fabricate(:status, account: identity.account, text: 'Thanks.'))).to eq('source' => nil, 'limit' => I18n.t('creator_voices.limits.general'), 'reviewed_at' => nil)
  end

  it 'says nothing for another account that calls itself a bot' do
    imitator = Fabricate(:account, actor_type: 'Service')

    expect(shown(Fabricate(:status, account: imitator, text: text))).to be_nil
  end

  it 'says nothing for a creator that is not active' do
    identity.update!(status: 'paused')

    expect(shown(Fabricate(:status, account: identity.account, text: text))).to be_nil
  end

  it 'refuses a voice it does not know' do
    expect { identity.update!(archetype: 'prophet') }.to raise_error(ActiveRecord::RecordInvalid)
  end
end
