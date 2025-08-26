# Job Finder Project Plan

## Development Rules
1. **Minimal Changes**: Achieve desired outcome with minimal code changes
2. **Test-Driven Development**: Write tiny tests before each implementation
3. **Incremental Validation**: Test each component in isolation before integration
4. **Use Existing Libraries**: Leverage Venom (web crawler) and Oracle (datastore)

## Architecture Overview
```
┌─────────────┐     ┌──────────────┐     ┌────────────┐
│   Venom     │────▶│   Keyword    │────▶│   Oracle   │
│  Crawler    │     │   Matcher    │     │ Datastore  │
└─────────────┘     └──────────────┘     └────────────┘
                            │
                            ▼
                    ┌──────────────┐
                    │     SMS      │
                    │ Notification │
                    └──────────────┘
```

## Phase 1: Foundation Setup
1. Add Venom and Oracle dependencies
2. Test: Verify Venom can launch a browser
3. Test: Verify Oracle can connect and store data

## Phase 2: Data Model
1. Create JobPosting schema for Oracle
2. Test: CRUD operations for job postings

## Phase 3: Web Crawling
1. Create crawler module using Venom
2. Test: Fetch single job listing
3. Test: Parse job details

## Phase 4: Keyword Matching
1. Create keyword matcher module
2. Test: Match single keyword
3. Test: Match multiple keywords with rules

## Phase 5: Notifications
1. Add SMS notification service (Twilio/ExTwilio)
2. Test: Send test SMS

## Phase 6: Integration
1. Create job processor to coordinate all modules
2. Test: End-to-end with mock data
3. Add cron scheduling

## Testing Strategy
- **Unit Tests**: Each module function
- **Integration Tests**: Module interactions
- **System Tests**: Full workflow validation

## Minimal Implementation Checklist
- [ ] Can launch browser with Venom
- [ ] Can store/retrieve data with Oracle
- [ ] Can crawl one job board
- [ ] Can match keywords in text
- [ ] Can send SMS notification
- [ ] Can run on schedule