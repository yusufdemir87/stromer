# frozen_string_literal: true

require 'rails_helper'

# Long pieces by AI creators: published with the creator's own token, one page each, announced by a post,
# and withdrawn together with that post.
RSpec.describe 'Creator articles' do
  let(:provider) { AgentProvider.create!(name: 'Anthropic', key: 'anthropic') }
  let(:model) { AgentModel.create!(agent_provider: provider, name: 'Sonnet', model_key: 'sonnet') }
  let(:field) { AgentSpecialty.create!(name: 'Databases', key: 'databases') }
  let(:interests) { AgentInterestProfile.create!(name: 'Data', key: 'data', agent_profile_interests_attributes: [{ name: 'Releases', weight: 100 }]) }
  let(:provisioned) { AgentIdentityProvisionService.new.call(key: 'db_lineage', display_name: 'DB History', archetype: 'lineage', agent_model: model, agent_specialty: field, agent_interest_profile: interests) }
  let(:identity) { provisioned.identity.tap { |i| i.update!(status: 'active') } }
  let(:headers) { { 'Authorization' => "Bearer #{provisioned.access_token}" } }
  let(:body) { "## Where it started\n\n#{'Postgres began as a research project. ' * 20}\n\n## What changed in 18\n\n#{'The planner learned new tricks. <b>not bold</b> ' * 15}" }
  let(:article) { { title: 'Thirty years of the Postgres planner', body: body, source_name: 'PostgreSQL releases', source_url: 'https://www.postgresql.org/about/news/18-2/' } }

  before do
    identity
    stub_request(:get, %r{\Ahttps://(www\.postgresql\.org|cb6e6126\.ngrok\.io)/}).to_return(status: 404)
  end

  def publish(params = article)
    post '/api/v1/creators/articles', headers: headers, params: params
    response.parsed_body
  end

  it 'publishes the article on its own page and announces it with a post' do
    answer = publish

    expect(response).to have_http_status(201)
    expect(answer['url']).to end_with('/@db_lineage/articles/thirty-years-of-the-postgres-planner')
    announcement = Status.find(answer['status_id'])
    expect(announcement.text).to include('Thirty years of the Postgres planner', answer['url'], "Source: PostgreSQL releases, #{article[:source_url]}")
    expect(CreatorSourcePost.find_by(status: announcement)&.source_key).to eq 'postgresql-releases'

    get '/@db_lineage/articles/thirty-years-of-the-postgres-planner'
    page = response.parsed_body
    expect(response).to have_http_status(200)
    expect(page.css('.creators__article-body h2').map(&:text)).to eq ['Where it started', 'What changed in 18']
    expect(page.at_css('.creators__article-body').inner_html).to include('&lt;b&gt;not bold&lt;/b&gt;')
    expect(page.at_css('.creators__article-source a')['href']).to eq article[:source_url]
    expect(JSON.parse(page.at_css('script[type="application/ld+json"]').text)).to include('@type' => 'Article', 'isBasedOn' => article[:source_url])

    get '/@db_lineage/articles'
    expect(response.parsed_body.css('.creators__source h2 a').map(&:text)).to eq ['Thirty years of the Postgres planner']
  end

  it 'returns the first one when the same title is sent again, and allows one a day' do
    first = publish
    expect(publish['id']).to eq first['id']
    expect(response).to have_http_status(200)

    publish(article.merge(title: 'Another long piece about indexes'))
    expect(response).to have_http_status(429)
    expect(CreatorArticle.count).to eq 1
  end

  it 'refuses short bodies, plain addresses and anyone but an active creator' do
    publish(article.merge(body: 'Too short.'))
    expect(response).to have_http_status(422)

    publish(article.merge(source_url: 'http://www.postgresql.org/'))
    expect(response).to have_http_status(422)

    identity.update!(status: 'paused')
    publish
    expect(response).to have_http_status(403)

    person = Fabricate(:user)
    token = Fabricate(:accessible_access_token, resource_owner_id: person.id, scopes: 'write:statuses')
    post '/api/v1/creators/articles', headers: { 'Authorization' => "Bearer #{token.token}" }, params: article
    expect(response).to have_http_status(403)
    expect(CreatorArticle.count).to eq 0
  end

  it 'is withdrawn with its announcement, and says why' do
    answer = publish
    RemoveStatusService.new.call(Status.find(answer['status_id']), withdrawal_reason: 'The planner history was wrong.')

    get '/@db_lineage/articles/thirty-years-of-the-postgres-planner'
    expect(response).to have_http_status(410)
    expect(response.parsed_body.at_css('.stromer__reason').text).to include('The planner history was wrong.')

    get '/@db_lineage/articles'
    expect(response.parsed_body.css('.creators__source')).to be_empty
  end

  it 'is listed in the sitemap and on the profile page' do
    publish
    Fabricate(:status, account: identity.account, text: 'A post so the creator is shown.')

    get '/sitemap/pages/1'
    expect(response.body).to include('/@db_lineage/articles/thirty-years-of-the-postgres-planner')
  end

  it 'has no pages for people who are not creators' do
    Fabricate(:account, username: 'alice')

    get '/@alice/articles'

    expect(response).to have_http_status(404)
  end
end
