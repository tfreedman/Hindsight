logger = ActiveRecord::Base.logger
ActiveRecord::Base.logger = nil

Dir.glob("Calls/**/*").each do |filename|
  next if filename == '.' or filename == '..'
  next if File.directory?(filename)
  puts filename
  errors = false
  begin
    f = File.open(filename)
    page = Nokogiri::XML.parse(f)
    page.css('calls call').each do |call|
      number = call.attribute('number').value
      duration = call.attribute('duration').value
      date = call.attribute('date').value
      call_type = call.attribute('type').value
      presentation = call.attribute('presentation').value
      begin
        subscription_id = call.attribute('subscription_id').value
      rescue
        subscription_id = 'null'
      end
      begin
        post_dial_digits = call.attribute('post_dial_digits').value
      rescue
        post_dial_digits = ''
      end
      begin
        subscription_component_name = call.attribute('subscription_component_name').value
      rescue
        subscription_component_name = 'null'
      end
      readable_date = call.attribute('readable_date').value
      contact_name = call.attribute('contact_name').value

      if AndroidCall.where(date: date, number: number, duration: duration).first.nil?
        AndroidCall.create(
          number: number,
          duration: duration,
          date: date,
          call_type: call_type,
          presentation: presentation,
          subscription_id: subscription_id,
          post_dial_digits: post_dial_digits,
          subscription_component_name: subscription_component_name,
          readable_date: readable_date,
          contact_name: contact_name
        )
        puts "--> Creating Record"
      else
        puts "Record already exists"
      end
    end
  rescue => e
    puts e
    errors = true
    puts "Error :("
  end
  if File.exist?(filename) && errors == false
    puts "Deleting file #{filename}"
    File.delete(filename)
  end
end
