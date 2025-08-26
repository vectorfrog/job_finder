# Development Workflow: Test-First Approach

## Core Principle: Tiny Tests First
Before implementing any feature, write the smallest possible test to validate the capability.

## Examples of Tiny Tests

### 1. Browser Launch Test (Venom)
```elixir
test "can start browser session" do
  {:ok, _session} = Venom.start_session()
end
```

### 2. Database Connection Test (Oracle)
```elixir
test "can connect to Oracle" do
  {:ok, _conn} = Oracle.connect()
end
```

### 3. Single Element Scrape Test
```elixir
test "can find job title on page" do
  {:ok, session} = Venom.start_session()
  {:ok, _} = Venom.navigate_to(session, "https://example-job-site.com")
  {:ok, title} = Venom.find_element(session, ".job-title")
  assert title != nil
end
```

### 4. Keyword Match Test
```elixir
test "can detect keyword in text" do
  text = "Looking for Elixir developer with Phoenix experience"
  assert JobFinder.KeywordMatcher.matches?(text, ["elixir"])
end
```

### 5. SMS Send Test
```elixir
test "can send test SMS" do
  {:ok, _} = JobFinder.Notifier.send_test_message("+1234567890")
end
```

## Test Progression Pattern
1. **Capability Test**: Can the tool do X at all?
2. **Simple Case Test**: Can it handle basic scenario?
3. **Edge Case Test**: What about errors/timeouts?
4. **Integration Test**: Can components work together?

## Red-Green-Refactor Cycle
1. Write failing test (Red)
2. Write minimal code to pass (Green)
3. Refactor only if needed (Minimal changes rule)

## Integration Test Example
```elixir
test "full workflow with single job" do
  # 1. Mock job page
  # 2. Crawl it
  # 3. Check keyword match
  # 4. Verify notification would be sent
  # 5. Verify stored in Oracle
end
```