# frozen_string_literal: true

module SaytimeWeather
  # Scratch files weather.rb hands to saytime.rb (temperature, condition text, extras).
  # saytime.rb turns them into speech with asl3-tts (see WeatherSpeech).
  module WeatherScratch
    SCRATCH_NAMES = %w[temperature condition.txt condition.ulaw timezone weather_extras.json].freeze

    def cleanup_old_files
      SCRATCH_NAMES.each do |name|
        file = temp_path(name)
        File.unlink(file) if File.exist?(file)
      rescue SystemCallError
        nil
      end
    end

    # Condition as plain text for the spoken announcement (e.g. "Partly Cloudy").
    def write_condition_file(condition_text)
      text = condition_text.to_s.strip
      return false if text.empty?

      File.write(temp_path('condition.txt'), text)
      true
    rescue SystemCallError => e
      warn("Error writing condition file: #{e.message}", true)
      false
    end
  end
end
