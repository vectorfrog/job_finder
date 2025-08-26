import Config

# Configure Wallaby to use visible Chrome (not headless)
# This affects Venom since Venom uses Wallaby under the hood
config :wallaby,
  driver: Wallaby.Chrome,
  headless: false,
  chrome: [
    binary: "/Applications/Google Chrome.app/Contents/MacOS/Google Chrome",
    args: [
      "--no-sandbox",
      "--disable-dev-shm-usage", 
      "--disable-extensions",
      "--window-size=1280,800"
    ]
  ]