# frozen_string_literal: true

require 'rails_helper'

RSpec.describe ChartCard do
  def render(**)
    described_class.render(title: 'Days between releases', labels: %w(a b c d), values: [10, 30, 20, 5], unit: 'days', source: 'Example', **)
  end

  def image(png)
    Vips::Image.new_from_buffer(png, '')
  end

  it 'draws a 1200 x 675 PNG' do
    png = render

    expect(png.bytes.first(8)).to eq [137, 80, 78, 71, 13, 10, 26, 10]
    expect(image(png)).to have_attributes(width: 1200, height: 675)
  end

  it 'draws the tallest bar taller than the others, and the last bar in the accent colour' do
    picture = image(render(values: [10, 40, 20, 5]))
    slot = (1200 - 144) / 4.0
    pixel = ->(index, y) { picture.getpoint((72 + (slot * index) + (slot / 2)).round, y).first(3).map(&:round) }

    expect(pixel.call(1, 300)).to eq ChartCard::BAR
    expect(pixel.call(0, 300)).to eq ChartCard::BACKGROUND
    expect(pixel.call(3, 515)).to eq ChartCard::ACCENT
  end

  it 'gives the same picture for the same numbers' do
    first = render
    second = render

    expect(first).to eq second
  end

  it 'refuses what is not a chart' do
    expect { render(values: [1, 2], labels: %w(a b)) }.to raise_error(ChartCard::Invalid)
    expect { render(values: [1, Float::NAN, 3]) }.to raise_error(ChartCard::Invalid)
    expect { render(title: ' ') }.to raise_error(ChartCard::Invalid)
    expect { render(labels: ['a', '', 'c', 'd']) }.to raise_error(ChartCard::Invalid)
  end

  it 'writes the numbers as words' do
    expect(described_class.description(title: 'T', labels: %w(a b), values: [1, 2.5], unit: 'days')).to eq 'Bar chart. T. a: 1 days; b: 2.5 days.'
  end
end
