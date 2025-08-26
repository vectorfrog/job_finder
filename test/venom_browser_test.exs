defmodule JobFinder.VenomBrowserTest do
  use ExUnit.Case

  @moduletag :browser

  test "can start browser session with Venom" do
    # Start the Venom application
    {:ok, _} = Application.ensure_all_started(:venom)
    
    # Start a browser session
    {:ok, session} = Venom.start_session()
    
    assert session != nil
    
    # Clean up (Wallaby should handle this)
    Wallaby.end_session(session)
  end

  test "can navigate to a page using Venom" do
    {:ok, _} = Application.ensure_all_started(:venom)
    
    # Start session
    {:ok, session} = Venom.start_session()
    
    # Navigate to a simple test page
    session = Venom.navigate(session, "https://example.com")
    
    # Verify we can get text from the page
    text = Venom.get_text(session, "h1")
    assert text == "Example Domain"
    
    Wallaby.end_session(session)
  end
end