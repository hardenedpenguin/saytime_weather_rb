# frozen_string_literal: true

require 'rbconfig'

module SaytimeWeather
  module SaytimeWeatherBridge
    include WeatherSpeech
    def process_weather(location_id)
      return '' unless @options[:weather_enabled]
      return '' unless weather_location_present?(location_id)

      # Weather is spoken by asl3-tts; fail fast (before network calls) if it is missing.
      unless tts_available?
        error("asl-tts not found at #{Paths.asl_tts_bin}")
        error('  Hint: install asl3-tts (apt install asl3-tts), or run with --no-weather')
        @critical_error = true
        return ''
      end

      location_id = nil if gps_weather_enabled?

      if location_id && !location_id.empty?
        unless location_id.match?(/\A[a-zA-Z0-9\s\-_.,]+\z/)
          error('Invalid location ID format. Use postal code, airport code, or lat,lon coordinates.')
          error("  Location: #{location_id}")
          @critical_error = true
          return ''
        end
      end

      unless invoke_weather_script(location_id)
        label = location_id.to_s.empty? ? 'gps' : location_id
        error('Weather script failed:')
        error("  Location: #{label}")
        error("  Hint: Check that weather.rb completed successfully and location ID is valid")
        @critical_error = true
        return ''
      end

      build_weather_sound_files
    end

    private

    def invoke_weather_script(location_id)
      if @options[:weather_subprocess]
        run_weather_subprocess(location_id)
      else
        SaytimeWeather.run_weather(location_id, weather_invoke_options)
      end
    end

    def run_weather_subprocess(location_id)
      weather_script = Paths.weather_script_path
      args = weather_subprocess_argv(location_id)

      # Share this run's scratch directory so saytime can read the files weather.rb writes.
      env = SaytimeWeather::RunContext.child_env
      if File.executable?(weather_script)
        system(env, weather_script, *args)
      else
        system(env, RbConfig.ruby, weather_script, *args)
      end
    end

    def weather_subprocess_argv(location_id)
      args = []
      args << '-v' if @options[:verbose]
      args << '--gps' if gps_weather_enabled?
      args += ['-c', @options[:config_file]] if @options[:config_file]
      args += ['-d', @options[:default_country]] if @options[:default_country]
      args += ['-t', @config['Temperature_mode']] if @config['Temperature_mode']
      args << '--no-condition' if @config['process_condition'] == 'NO'
      args << location_id if location_id && !location_id.empty?
      args
    end

    def weather_invoke_options
      opts = { verbose: @options[:verbose] }
      opts[:use_gps] = true if gps_weather_enabled?
      opts[:config_file] = @options[:config_file] if @options[:config_file]
      opts[:default_country] = @options[:default_country] if @options[:default_country]
      opts[:temperature_mode] = @config['Temperature_mode'] if @config['Temperature_mode']
      opts[:no_condition] = true if @config['process_condition'] == 'NO'
      opts
    end

    def weather_location_present?(location_id)
      gps_weather_enabled? || !location_id.to_s.empty?
    end

    # Speak the weather with asl3-tts and return the rendered .ulaw path (with a short
    # stock silence lead-in), or '' when there is nothing to play.
    def build_weather_sound_files
      temp_file = tmp_file('temperature')
      unless File.exist?(temp_file)
        error("Temperature file not found after running weather script")
        error("  Expected: #{temp_file}")
        error("  Hint: Check that weather.rb completed successfully")
        return ''
      end

      temp = File.read(temp_file).strip.to_i
      condition = read_weather_condition_file(tmp_file('condition.txt'))
      extras = read_weather_extras_file(tmp_file('weather_extras.json'))
      temp_mode = @config['Temperature_mode'] || 'F'

      text = weather_speech_text(temp, condition, extras, temp_mode)
      info("Weather announcement: #{text}") if @options[:verbose]

      speech_file = render_weather_speech(text)
      unless speech_file
        @critical_error = true
        return ''
      end

      sound_dir = @options[:custom_sound_dir] || Paths.asterisk_sounds_en
      "#{sound_dir}/silence/1.ulaw #{speech_file} "
    end
  end
end
