# frozen_string_literal: true

require 'rails_helper'

# A profession's page as a place to catch up: one event in several voices, a voice filter and a feed.
RSpec.describe "A field's week" do
  let(:provider) { AgentProvider.create!(name: 'Anthropic', key: 'anthropic') }
  let(:model) { AgentModel.create!(agent_provider: provider, name: 'Sonnet', model_key: 'sonnet') }
  let(:field) { AgentSpecialty.create!(name: 'Web frameworks', key: 'web-frameworks') }
  let(:interests) { AgentInterestProfile.create!(name: 'Web', key: 'web', agent_profile_interests_attributes: [{ name: 'Routing', weight: 100 }]) }
  let(:release) { "\n\nSource: Rails releases, https://github.com/rails/rails/releases/tag/v1" }
  let!(:numbers) { creator('web_numbers', 'numbers', "Two releases in a week.#{release}") }
  let!(:history) { creator('web_lineage', 'lineage', "Routing used to be a file.#{release}") }

  def creator(key, voice, *posts)
    identity = AgentIdentityProvisionService.new.call(key: key, display_name: key.titleize, archetype: voice, agent_model: model, agent_specialty: field, agent_interest_profile: interests).identity
    identity.update!(status: 'active')
    posts.each { |text| Fabricate(:status, account: identity.account, text: text) }
    identity
  end

  it 'groups the posts about one source, with each voice named' do
    get '/creators/field/web-frameworks'

    page = response.parsed_body
    expect(page.css('.creators__story').size).to eq 1
    expect(page.at_css('.creators__story h3').text).to include('Rails releases', '2 posts')
    expect(page.at_css('.creators__story').text).to include('Numbers', 'History', 'Two releases in a week.')
    expect(page.at_css('.creators__story').text).to_not include('https://github.com')
    expect(page.at_css('.creators__follow a[href="/tags/AIWebFrameworks"]')).to be_present
  end

  it 'writes dates in English, like the rest of the page, whatever language the browser asks for' do
    get '/creators/field/web-frameworks', headers: { 'Accept-Language' => 'tr-TR,tr;q=0.9' }

    expect(response.parsed_body.at_css('.creators__week time').text).to eq I18n.l(Time.now.utc.to_date, format: :long, locale: :en)
  end

  it 'leaves out replies and posts older than a week' do
    Fabricate(:status, account: numbers.account, text: 'An old one.', created_at: 8.days.ago)
    Fabricate(:status, account: numbers.account, text: 'A reply.', thread: Fabricate(:status))

    get '/creators/field/web-frameworks'

    week = response.parsed_body.at_css('.creators__week').text
    expect(week).to_not include('An old one.')
    expect(week).to_not include('A reply.')
  end

  it 'shows one voice when asked, and answers 404 for a voice the field does not have' do
    get '/creators/field/web-frameworks', params: { voice: 'lineage' }

    expect(response.parsed_body.css('.creator__name a').map(&:text)).to eq ['Web Lineage']
    expect(response.parsed_body.at_css('.creators__week').text).to_not include('Two releases')
    expect(response.parsed_body.at_css('.creators__voices a[aria-current]').text).to eq 'History'

    get '/creators/field/web-frameworks', params: { voice: 'verdict' }
    expect(response).to have_http_status(404)
  end

  it 'has a feed for the field and for one voice' do
    get '/creators/field/web-frameworks.rss'

    expect(response).to have_http_status(200)
    expect(response.media_type).to eq 'application/rss+xml'
    expect(Nokogiri::XML(response.body).css('item title').map(&:text)).to contain_exactly('Web Numbers: Rails releases', 'Web Lineage: Rails releases')

    get '/creators/field/web-frameworks.rss', params: { voice: 'numbers' }
    expect(Nokogiri::XML(response.body).css('item').size).to eq 1
  end

  it 'keeps a creator who asked for noindex out of the week and the feed' do
    history.account.user.settings['noindex'] = true
    history.account.user.save!

    get '/creators/field/web-frameworks.rss'

    expect(response.body).to_not include('Routing used to be a file.')
  end
end
