# JobFinder

An Elixir-based job board scraper that automatically monitors career sites for new opportunities matching your criteria. Built with Venom (web scraping) and Oracle (persistent storage) to efficiently collect and track job postings.

## Features

- 🔍 **Smart Job Scraping**: Two-phase approach that first collects URLs, then extracts detailed information
- 💾 **Duplicate Detection**: Uses Oracle storage to avoid re-scraping known jobs
- 🚀 **JavaScript-Enabled**: Handles modern SPAs with dynamic content and pagination
- 📊 **Structured Data**: Extracts comprehensive job details including descriptions, requirements, and metadata
- 🔄 **Cron-Ready**: Designed to run periodically and track only new postings

## Prerequisites

- Elixir 1.15+
- ChromeDriver installed (`brew install chromedriver` on macOS)
- Chrome browser
- Git access to Venom and Oracle repositories

## Installation

1. Clone the repository:
```bash
git clone git@github.com:vectorfrog/job_finder.git
cd job_finder
```

2. Install dependencies:
```bash
mix deps.get
```

3. If ChromeDriver is quarantined on macOS:
```bash
xattr -d com.apple.quarantine /opt/homebrew/bin/chromedriver
```

## Usage

### Quick Start

```elixir
# Start iex with the project
iex -S mix

# Initialize the application
JobFinder.start()

# Use the Adobe scraper
alias JobFinder.Scrapers.Adobe
{:ok, session} = Adobe.create_session()
session = Adobe.navigate_to_search(session)

# Scrape jobs from first 5 pages
all_jobs = Adobe.scrape_all_pages(session, 5)

# Clean up
Wallaby.end_session(session)

# View results
IO.puts("Found #{length(all_jobs)} jobs")
Enum.each(all_jobs, fn job ->
  IO.puts("• #{job.title} - #{job.location}")
end)
```

### Scraping Specific Pages

```elixir
# Scrape only URLs from index pages (Phase 1)
job_urls = Adobe.collect_all_job_urls(session, 10)
IO.puts("Found #{length(job_urls)} job URLs")

# Scrape details from specific URLs (Phase 2)
jobs = Adobe.scrape_job_details_from_urls(session, job_urls)
```

### Using Storage Optimization

```elixir
# This will skip jobs already in Oracle storage
jobs = Adobe.scrape_current_page_with_storage(session)

# Check if a job exists
Adobe.job_exists?("https://careers.adobe.com/us/en/job/R154821")

# Retrieve a stored job
{:ok, job} = Adobe.get_stored_job("https://careers.adobe.com/us/en/job/R154821")
```

### Custom Search Parameters

```elixir
# Search different locations
custom_params = %{
  qcity: "San Jose",
  qstate: "California",
  qcountry: "United States of America"
}
session = Adobe.navigate_to_search(session, custom_params)
```

## Running Tests

```bash
# Run all tests
mix test

# Run only Adobe scraper tests
mix test test/adobe_test.exs

# Run with browser visible (non-headless)
mix test --only browser
```

## Job Posting Structure

Each scraped job contains:

```elixir
%JobFinder.JobPosting{
  id: "https://careers.adobe.com/us/en/job/R154821",  # URL as unique ID
  title: "Sr. Design Engineer, Video/3D/AI",
  company: "Adobe",
  location: "Remote",
  description: "Full job description...",
  url: "https://careers.adobe.com/us/en/job/R154821",
  source: :adobe,
  posted_date: ~D[2025-05-27],
  scraped_at: ~U[2025-08-26 20:30:00Z],
  keywords: ["design", "engineer", "video", "ai"],
  metadata: %{
    job_id: "R154821",
    experience_level: "Senior",
    job_type: "Full-time"
  }
}
```

## Oracle Storage

Jobs are automatically stored in Oracle with the URL as the primary key:

```elixir
# Storage key format
{:adobe_job, "https://careers.adobe.com/us/en/job/R154821"}

# View all stored Adobe jobs
Oracle.keys(:job_finder) 
|> Enum.filter(fn {type, _} -> type == :adobe_job end)
|> length()
```

## Cron Setup

To run periodically, add to your crontab:

```bash
# Run every 6 hours
0 */6 * * * cd /path/to/job_finder && mix run lib/scripts/scrape_adobe.exs
```

Create `lib/scripts/scrape_adobe.exs`:

```elixir
JobFinder.start()
alias JobFinder.Scrapers.Adobe

{:ok, session} = Adobe.create_session()
session = Adobe.navigate_to_search(session)

# Scrape new jobs
jobs = Adobe.scrape_all_pages(session, 10)
new_jobs = Enum.filter(jobs, fn job -> 
  # Filter for jobs posted in last 7 days
  Date.diff(Date.utc_today(), job.posted_date || Date.utc_today()) <= 7
end)

IO.puts("Found #{length(new_jobs)} new jobs")

# TODO: Add notification logic here for matching keywords

Wallaby.end_session(session)
```

## Architecture

- **JobPosting**: Core data structure for all job postings
- **Scrapers.Adobe**: Adobe-specific scraping logic with pagination support
- **Oracle Integration**: Persistent storage with duplicate detection
- **Venom/Wallaby**: Browser automation for JavaScript-heavy sites

## Troubleshooting

### Browser doesn't open
- Ensure ChromeDriver is installed: `chromedriver --version`
- Check Chrome is installed at: `/Applications/Google Chrome.app`

### Pagination not working
- Adobe uses JavaScript navigation, not URL changes
- The scraper waits 8+ seconds for content to load
- Check browser console for errors during testing

### Jobs not storing
- Ensure Oracle is started: `{:ok, _} = Application.ensure_all_started(:oracle)`
- Check storage with: `Oracle.get(:job_finder, {:adobe_job, job_url})`

## Future Enhancements

- [ ] Add more job board scrapers (LinkedIn, Indeed, etc.)
- [ ] Implement keyword matching and notifications
- [ ] Create web UI for managing searches
- [ ] Add SMS/email notifications for matches
- [ ] Support for more search filters

