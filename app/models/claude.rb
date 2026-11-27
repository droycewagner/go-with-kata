module Claude
  class Error < StandardError; end
  class RateLimited < Error; end
  class Failed < Error; end
end
