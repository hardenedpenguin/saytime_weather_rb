# frozen_string_literal: true

require 'json'
require 'timeout'

module SaytimeWeather
  # Builds the spoken weather announcement and renders it with asl3-tts (asl-tts).
  # The result is a single .ulaw file that saytime concatenates after the time sounds,
  # so no weather sound files need to be installed.
  module WeatherSpeech
    TTS_TIMEOUT_SECONDS = 120
    SPEECH_BASENAME = 'weather-speech'

    WIND_DIRECTION_WORDS = {
      'N' => 'north',
      'NNE' => 'north northeast',
      'NE' => 'northeast',
      'ENE' => 'east northeast',
      'E' => 'east',
      'ESE' => 'east southeast',
      'SE' => 'southeast',
      'SSE' => 'south southeast',
      'S' => 'south',
      'SSW' => 'south southwest',
      'SW' => 'southwest',
      'WSW' => 'west southwest',
      'W' => 'west',
      'WNW' => 'west northwest',
      'NW' => 'northwest',
      'NNW' => 'north northwest'
    }.freeze

    # --- Text ---------------------------------------------------------------

    # Full spoken announcement: condition, temperature, then optional announce_* extras.
    def weather_speech_text(temp, condition, extras, temp_mode)
      sentences = []
      cond = clean_speech_phrase(condition)
      sentences << (cond.empty? ? 'Current weather.' : "Weather conditions, #{cond}.")
      sentences << "Temperature, #{spoken_signed(temp)} degrees."

      if extras.is_a?(Array)
        extras.each do |segment|
          sentence = weather_extra_sentence(segment, temp_mode)
          sentences << sentence if sentence
        end
      end

      sentences.join(' ')
    end

    def weather_extra_sentence(segment, temp_mode)
      return nil unless segment.is_a?(Hash)

      metric = temp_mode != 'F'
      case segment['k']
      when 'humidity'
        speech_sentence('Humidity', "#{segment['v'].round} percent") if numeric?(segment['v'])
      when 'feels_like'
        speech_sentence('Feels like', "#{spoken_signed(segment['v'].round)} degrees") if numeric?(segment['v'])
      when 'dewpoint'
        speech_sentence('Dewpoint', "#{spoken_signed(segment['v'].round)} degrees") if numeric?(segment['v'])
      when 'wind'
        wind_sentence(segment, metric)
      when 'pressure'
        return nil unless numeric?(segment['v'])

        if metric
          speech_sentence('Pressure', "#{segment['v'].round} hectopascals")
        else
          speech_sentence('Pressure', "#{spoken_decimal(segment['v'], 2)} inches of mercury")
        end
      when 'precip'
        return nil unless numeric?(segment['v']) && segment['v'].positive?

        speech_sentence('Precipitation', "#{spoken_decimal(segment['v'], 2)} #{metric ? 'millimeters' : 'inches'}")
      when 'uv'
        speech_sentence('U V index', segment['v'].round.to_s) if numeric?(segment['v'])
      when 'visibility'
        return nil unless numeric?(segment['v']) && !segment['v'].negative?

        speech_sentence('Visibility', "#{spoken_decimal(segment['v'], 1)} #{metric ? 'kilometers' : 'miles'}")
      end
    end

    def wind_sentence(segment, metric)
      speed = segment['speed']
      return nil unless numeric?(speed) && speed.positive?

      unit = metric ? 'kilometers per hour' : 'miles per hour'
      dir = WIND_DIRECTION_WORDS[segment['dir']] if segment['dir'].is_a?(String)
      body = dir ? "from the #{dir} at #{speed.round} #{unit}" : "#{speed.round} #{unit}"

      gust = segment['gust']
      body += ", gusts #{gust.round} #{unit}" if numeric?(gust) && gust > speed
      speech_sentence('Wind', body)
    end

    def speech_sentence(label, body)
      "#{label}, #{body}."
    end

    def numeric?(value)
      value.is_a?(Numeric)
    end

    def spoken_signed(value)
      n = value.to_f.round
      n.negative? ? "minus #{n.abs}" : n.to_s
    end

    # 29.92 -> "29 point 9 2" so digits are read individually, never as "ninety two".
    def spoken_decimal(value, places)
      rounded = value.round(places)
      whole = rounded.to_i
      frac = ((rounded - whole).abs * (10**places)).round
      return whole.to_s if frac.zero?

      "#{whole} point #{frac.to_s.rjust(places, '0').chars.join(' ')}"
    end

    # Condition text comes from a weather API; keep only what is safe and speakable.
    def clean_speech_phrase(text)
      text.to_s.gsub(/[^[:alnum:] ,.'\-\/%]/, ' ').gsub(/\s+/, ' ').strip[0, 120]
    end

    # --- Rendering ----------------------------------------------------------

    def tts_available?
      File.executable?(Paths.asl_tts_bin)
    end

    # Renders +text+ to a .ulaw file in this run's scratch dir. Returns the path, or nil
    # (after reporting the error) when asl3-tts is missing or fails.
    def render_weather_speech(text)
      bin = Paths.asl_tts_bin
      unless tts_available?
        error("asl-tts not found at #{bin}")
        error('  Hint: install asl3-tts (apt install asl3-tts) or set ASL_TTS_BIN')
        return nil
      end

      out_file = tmp_file("#{SPEECH_BASENAME}.ulaw")
      base = out_file.sub(/\.ulaw\z/, '')
      File.unlink(out_file) if File.exist?(out_file)

      cmd = [bin, '-t', text, '-f', base, '-F', 'ulaw'] + tts_option_args
      unless run_tts_command(cmd)
        error('asl-tts failed to render the weather announcement')
        error("  Command: #{bin} -t <text> -f #{base} -F ulaw")
        return nil
      end

      unless File.size?(out_file)
        error("asl-tts did not produce #{out_file}")
        return nil
      end

      out_file
    end

    # Optional weather.ini keys: tts_voice (female, male, or installed voice name)
    # and tts_length_scale (below 1.0 is faster, above is slower).
    def tts_option_args
      cfg = @config || {}
      args = []

      voice = cfg['tts_voice'].to_s.strip
      if voice.match?(/\A[A-Za-z0-9_.-]+\z/)
        args += ['-v', voice]
      elsif !voice.empty?
        warn("Ignoring invalid tts_voice: #{voice}")
      end

      scale = cfg['tts_length_scale'].to_s.strip
      if scale.match?(/\A\d+(\.\d+)?\z/) && scale.to_f.positive?
        args += ['-l', scale]
      elsif !scale.empty?
        warn("Ignoring invalid tts_length_scale: #{scale}")
      end

      args
    end

    def run_tts_command(cmd)
      err = @options && @options[:verbose] ? :err : File::NULL
      pid = Process.spawn(*cmd, out: File::NULL, err: err)
      begin
        Timeout.timeout(TTS_TIMEOUT_SECONDS) { Process.wait(pid) }
      rescue Timeout::Error
        begin
          Process.kill('TERM', pid)
          Process.wait(pid)
        rescue SystemCallError
          nil
        end
        error("asl-tts timed out after #{TTS_TIMEOUT_SECONDS}s")
        return false
      end
      $?.success?
    rescue SystemCallError => e
      error("Could not run asl-tts: #{e.message}")
      false
    end

    # --- Scratch inputs written by weather.rb ---------------------------------

    def read_weather_extras_file(path)
      return [] unless path && File.exist?(path)

      data = JSON.parse(File.read(path))
      data.is_a?(Array) ? data : []
    rescue JSON::ParserError
      []
    end

    def read_weather_condition_file(path)
      return '' unless path && File.exist?(path)

      File.read(path).to_s.strip
    rescue SystemCallError
      ''
    end
  end
end
