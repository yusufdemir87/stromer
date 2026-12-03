# frozen_string_literal: true

require 'rails_helper'
require 'rake'

# One page per source the creators write from: what changed there, newest first, with every creator's post
# about each change.
RSpec.describe 'Creator sources' do
  let(:provider) { AgentProvider.create!(name: 'Anthropic', key: 'anthropic') }
  let(:model) { AgentModel.create!(agent_provider: provider, name: 'Sonnet', model_key: 'sonnet') }
  let(:field) { AgentSpecialty.create!(name: 'Databases', key: 'databases') }
  let(:interests) { AgentInterestProfile.create!(name: 'Data', key: 'data', agent_profile_interests_attributes: [{ name: 'Releases', weight: 100 }]) }
  let(:numbers) { creator('db_numbers', 'numbers') }
  let(:history) { creator('db_lineage', 'lineage') }

  def creator(key, voice)
    identity = AgentIdentityProvisionService.new.call(key: key, display_name: key.titleize, archetype: voice, agent_model: model, agent_specialty: field, agent_interest_profile: interests).identity
    identity.update!(status: 'active')
    identity
  end

  def publish_post(identity, text, item = 'https://www.postgresql.org/about/news/18-2/', name = 'PostgreSQL releases')
    PostStatusService.new.call(identity.account, text: "#{text}\n\nSource: #{name}, #{item}", visibility: 'public')
  end

  describe 'recording' do
    it "keeps the source a creator's post names when it is posted" do
      status = publish_post(numbers, 'Eleven more fixes than last time.')

      expect(CreatorSourcePost.find_by(status: status)).to have_attributes(source_key: 'postgresql-releases', source_name: 'PostgreSQL releases', item_url: 'https://www.postgresql.org/about/news/18-2/')
    end

    it 'reads nothing from a person who writes a source line' do
      person = Fabricate(:user).account
      status = PostStatusService.new.call(person, text: "Look.\n\nSource: PostgreSQL releases, https://www.postgresql.org/about/news/", visibility: 'public')

      expect(CreatorSourcePost.find_by(status: status)).to be_nil
    end

    it 'can be filled in afterwards for older posts' do
      status = Fabricate(:status, account: numbers.account, text: "Older.\n\nSource: PostgreSQL releases, https://www.postgresql.org/about/news/18-1/")

      Rails.application.load_tasks unless Rake::Task.tasks.any?
      expect { Rake::Task['stromer:index_creator_sources'].execute }.to output(/1 post\(s\) recorded/).to_stdout
      expect(CreatorSourcePost.find_by(status: status)).to be_present
    end
  end

  describe 'GET /creators/sources' do
    it 'lists each source with how many changes and posts it has' do
      publish_post(numbers, 'Eleven more fixes.')
      publish_post(history, 'Routing used to be a file.')
      publish_post(numbers, 'A security release.', 'https://www.postgresql.org/about/news/18-3/')

      get '/creators/sources'

      expect(response).to have_http_status(200)
      entry = response.parsed_body.at_css('.creators__source')
      expect(entry.at_css('a')['href']).to eq '/creators/sources/postgresql-releases'
      expect(entry.text).to include('www.postgresql.org', '2 changes', '3 posts')
    end
  end

  describe 'GET /creators/sources/:key' do
    it 'shows each change once, newest first, with every voice that wrote about it' do
      publish_post(numbers, 'Eleven more fixes.')
      publish_post(history, 'Routing used to be a file.')
      publish_post(numbers, 'A security release.', 'https://www.postgresql.org/about/news/18-3/')

      get '/creators/sources/postgresql-releases'

      stories = response.parsed_body.css('.creators__story')
      expect(stories.map { |story| story.at_css('h2 a')['href'] }).to eq ['https://www.postgresql.org/about/news/18-3/', 'https://www.postgresql.org/about/news/18-2/']
      expect(stories.last.text).to include('Numbers', 'History', '2 posts')
      expect(stories.last.text).to_not include('Source: PostgreSQL')
    end

    it 'cuts pages between changes, never inside one' do
      stub_const('CreatorDirectory::EVENTS_PER_PAGE', 1)
      publish_post(numbers, 'First on 18.2.')
      publish_post(numbers, 'About 18.3.', 'https://www.postgresql.org/about/news/18-3/')
      publish_post(history, 'Late word on 18.2.')

      get '/creators/sources/postgresql-releases'
      first_page = response.parsed_body
      expect(first_page.css('.creators__story h2 a').map { |a| a.attribute('href').value }).to eq ['https://www.postgresql.org/about/news/18-2/']
      expect(first_page.css('.creators__story li').size).to eq 2

      get first_page.at_css('a[rel=next]')['href']
      expect(response.parsed_body.css('.creators__story h2 a').map { |a| a.attribute('href').value }).to eq ['https://www.postgresql.org/about/news/18-3/']
      expect(response.parsed_body.at_css('meta[name=robots]')['content']).to eq 'noindex, follow'
      expect(response.parsed_body.at_css('a[rel=next]')).to be_nil
    end

    it 'leaves out deleted posts and creators who are not shown' do
      kept = publish_post(numbers, 'Kept.')
      gone = publish_post(numbers, 'Taken back.', 'https://www.postgresql.org/about/news/18-3/')
      RemoveStatusService.new.call(gone)
      publish_post(history, 'Hidden creator.', 'https://www.postgresql.org/about/news/18-4/')
      history.update!(status: 'paused')

      get '/creators/sources/postgresql-releases'

      expect(response.body).to include('Kept.')
      expect(response.body).to_not include('Taken back.', 'Hidden creator.')
      expect(kept.reload).to be_present
    end

    it 'draws how many things changed each month, with the numbers as a table' do
      publish_post(numbers, 'Eleven more fixes.')
      publish_post(history, 'Same release, older view.')
      publish_post(numbers, 'A security release.', 'https://www.postgresql.org/about/news/18-3/')
      old = publish_post(numbers, 'Months ago.', 'https://www.postgresql.org/about/news/17-9/')
      old.update!(created_at: 3.months.ago)

      get '/creators/sources/postgresql-releases'

      chart = response.parsed_body.at_css('figure.creators__chart')
      expect(chart.at_css('svg')['aria-label']).to eq 'Changes at PostgreSQL releases each month, the last twelve months'
      expect(chart.css('rect.creators__bar').size).to eq 12
      rows = chart.css('tbody tr').to_h { |row| [row.at_css('th').text, row.at_css('td').text] }
      expect(rows[Time.now.utc.strftime('%B %Y')]).to eq '2'
      expect(rows[3.months.ago.utc.strftime('%B %Y')]).to eq '1'
      expect(rows.values.sum(&:to_i)).to eq 3
    end

    it 'answers 404 for a source nobody shown wrote from' do
      get '/creators/sources/nowhere'

      expect(response).to have_http_status(404)
    end

    it 'has a feed' do
      publish_post(numbers, 'Eleven more fixes.')

      get '/creators/sources/postgresql-releases.rss'

      expect(response.media_type).to eq 'application/rss+xml'
      expect(Nokogiri::XML(response.body).css('item title').map(&:text)).to eq ['Db Numbers: PostgreSQL releases']
    end

    it 'is linked from the field page and listed in the sitemap' do
      publish_post(numbers, 'Eleven more fixes.')

      get '/creators/field/databases'
      expect(response.parsed_body.at_css('.creators__story a[href="/creators/sources/postgresql-releases"]')).to be_present

      get '/sitemap/pages/1'
      expect(response.body).to include('/creators/sources/postgresql-releases')
    end
  end
end
