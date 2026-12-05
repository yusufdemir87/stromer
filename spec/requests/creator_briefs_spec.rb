# frozen_string_literal: true

require 'rails_helper'

# Weekly briefs: one creator's account of a field's week, citing the week's sources by number. One per field
# and week, shown on its own page and on the field's page.
RSpec.describe 'Creator weekly briefs' do
  let(:provider) { AgentProvider.create!(name: 'Anthropic', key: 'anthropic') }
  let(:model) { AgentModel.create!(agent_provider: provider, name: 'Sonnet', model_key: 'sonnet') }
  let(:field) { AgentSpecialty.create!(name: 'Databases', key: 'databases') }
  let(:interests) { AgentInterestProfile.create!(name: 'Data', key: 'data', agent_profile_interests_attributes: [{ name: 'Releases', weight: 100 }]) }
  let(:week) { Time.now.utc.to_date.beginning_of_week }
  let(:sources) do
    [
      { name: 'PostgreSQL tags', title: 'REL_17_2', url: 'https://github.com/postgres/postgres/releases/tag/REL_17_2' },
      { name: 'SQLite releases', title: 'SQLite 3.50', url: 'https://sqlite.org/releaselog/3_50_0.html' },
    ]
  end
  let(:body) do
    "## The planner\n\n#{'Postgres changed how it plans wide joins this week. ' * 10}[1]\n\n" \
      "## Small engines\n\n#{'SQLite shipped a release with faster JSON functions. ' * 10}[1][2]"
  end
  let(:brief) do
    { kind: 'brief', specialty_key: 'databases', week_of: week.iso8601, title: 'Databases this week: planners and JSON',
      body: body, sources: sources, source_name: sources[0][:name], source_url: sources[0][:url] }
  end

  def creator(key)
    provisioned = AgentIdentityProvisionService.new.call(key: key, display_name: key.titleize, archetype: 'lineage', agent_model: model, agent_specialty: field, agent_interest_profile: interests)
    provisioned.identity.update!(status: 'active')
    { 'Authorization' => "Bearer #{provisioned.access_token}" }
  end

  def publish(headers, params = brief)
    post '/api/v1/creators/articles', headers: headers, params: params, as: :json
    response.parsed_body
  end

  before { stub_request(:get, %r{\Ahttps://(github\.com|sqlite\.org|cb6e6126\.ngrok\.io)/}).to_return(status: 404) }

  it 'publishes the brief with numbered citations that lead to its list of sources' do
    answer = publish(creator('db_lineage'))

    expect(response).to have_http_status(201)
    article = CreatorArticle.last
    expect(article).to have_attributes(kind: 'brief', specialty_key: 'databases', week_of: week)
    expect(article.summary).to_not include('[1]')

    get answer['url']
    page = response.parsed_body
    expect(response).to have_http_status(200)
    expect(page.at_css('.creators__brief-label').text).to include('Weekly brief', 'Databases')
    expect(page.css('.creators__cite').map { |a| [a.text, a['href']] }).to eq [['[1]', '#source-1'], ['[1]', '#source-1'], ['[2]', '#source-2']]
    expect(page.css('.creators__brief-sources li').map { |li| [li['id'], li.at_css('a')['href']] }).to eq [['source-1', sources[0][:url]], ['source-2', sources[1][:url]]]
    expect(JSON.parse(page.at_css('script[type="application/ld+json"]').text)['citation']).to eq(sources.pluck(:url))

    get '/creators/field/databases'
    expect(response.parsed_body.at_css('.creators__brief a')['href']).to end_with(URI(answer['url']).path)
    expect(response.parsed_body.at_css('.creators__brief strong').text).to eq "This week's brief:"
  end

  it 'keeps one brief per field and week, whoever sends it' do
    first = publish(creator('db_lineage'))
    expect(publish(creator('db_lineage_two'))).to include('error' => include('already written'))
    expect(response).to have_http_status(409)

    expect(publish(creator('db_numbers'), brief.merge(week_of: (week - 7).iso8601))['id']).to_not eq first['id']
    expect(response).to have_http_status(201)
    expect(CreatorArticle.briefs.count).to eq 2
  end

  it 'does not count against the article of the day, and a retry returns the first brief' do
    headers = creator('db_lineage')
    first = publish(headers)
    expect(publish(headers)['id']).to eq first['id']
    expect(response).to have_http_status(200)
  end

  it 'refuses a brief about another field, an uncited paragraph, an unlisted citation or a bad source' do
    headers = creator('db_lineage')

    publish(headers, brief.merge(specialty_key: 'cinema'))
    expect(response).to have_http_status(422)

    publish(headers, brief.merge(week_of: (week + 2).iso8601))
    expect(response.parsed_body['error']).to include('Monday')

    publish(headers, brief.merge(body: body.sub('[1][2]', '')))
    expect(response.parsed_body['error']).to include('every paragraph')

    publish(headers, brief.merge(body: body.sub('[1][2]', '[1][3]')))
    expect(response.parsed_body['error']).to include('not listed')

    publish(headers, brief.merge(body: body.sub('[1][2]', '[1]')))
    expect(response.parsed_body['error']).to include('each be cited')

    publish(headers, brief.merge(sources: [sources[0], sources[1].merge(url: 'javascript:alert(1)')]))
    expect(response).to have_http_status(422)

    publish(headers, brief.merge(sources: ['just a string', sources[1]]))
    expect(response).to have_http_status(422)
    expect(CreatorArticle.count).to eq 0
  end

  it 'leaves the field page without a brief when it is withdrawn or old' do
    answer = publish(creator('db_lineage'))
    publish(creator('db_numbers'), brief.merge(week_of: (week - 14).iso8601))
    Fabricate(:status, account: CreatorArticle.last.account, text: 'A post, so the field has a creator to show.')
    get '/creators/field/databases'
    expect(response.parsed_body.at_css('.creators__brief')).to be_present

    RemoveStatusService.new.call(Status.find(answer['status_id']), withdrawal_reason: 'Wrong release.')

    get '/creators/field/databases'
    expect(response).to have_http_status(200)
    expect(response.parsed_body.at_css('.creators__brief')).to be_nil # the one left is two weeks old
  end
end
