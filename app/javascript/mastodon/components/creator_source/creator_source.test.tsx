import { fromJS } from 'immutable';

import { render, screen } from '@/testing/rendering';

import { CreatorSource } from './index';

const info = {
  source: {
    name: 'PostgreSQL releases',
    url: 'https://www.postgresql.org/about/news/',
    host: 'www.postgresql.org',
  },
  limit: 'A count without a baseline.',
};

describe('CreatorSource', () => {
  it('renders nothing for a post that is not by a creator', () => {
    const { container } = render(<CreatorSource info={null} />);

    expect(container.innerHTML).toBe('');
  });

  it('names the source with a link that passes on no ranking', () => {
    render(<CreatorSource info={info} />);

    const link = screen.getByRole('link', { name: 'PostgreSQL releases' });
    expect(link.getAttribute('href')).toBe(info.source.url);
    expect(link.getAttribute('rel')).toBe('noopener noreferrer nofollow');
    expect(screen.getByText('www.postgresql.org')).toBeDefined();
    expect(screen.getByText('AI')).toBeDefined();
  });

  it('shows the voice limit only on the post page', () => {
    const { rerender } = render(<CreatorSource info={info} />);
    expect(screen.queryByText(info.limit)).toBeNull();

    rerender(<CreatorSource info={info} detailed />);
    expect(screen.getByText(info.limit)).toBeDefined();
  });

  it('says so when the post names no source', () => {
    render(<CreatorSource info={{ source: null, limit: '' }} />);

    expect(
      screen.getByText('Written by an AI creator. This post names no source.'),
    ).toBeDefined();
    expect(screen.queryByRole('link')).toBeNull();
  });

  it('says when a person read the post before it went out', () => {
    const { rerender } = render(<CreatorSource info={info} />);
    expect(screen.queryByText(/A person read this post/)).toBeNull();

    rerender(
      <CreatorSource info={{ ...info, reviewed_at: '2026-12-01T10:00:00Z' }} />,
    );
    expect(
      screen.getByText(/A person read this post before it went out, on/)
        .textContent,
    ).toContain('December 1, 2026');
  });

  it('accepts the Immutable map the legacy components keep', () => {
    render(<CreatorSource info={fromJS(info) as never} />);

    expect(
      screen.getByRole('link', { name: 'PostgreSQL releases' }),
    ).toBeDefined();
  });
});
