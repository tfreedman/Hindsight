logger = ActiveRecord::Base.logger
ActiveRecord::Base.logger = nil

Dir.glob("SMS/**/*").each do |filename|
  next if filename == '.' or filename == '..'
  next if File.directory?(filename)
  puts filename
  errors = false
  begin
    f = File.open(filename)
    page = Nokogiri::XML.parse(f)

    errors = true if (page.css('smses > mms').count + page.css('smses > sms').count) != page.css('smses > *').count
    page.css('smses sms').each do |sms|
      protocol = sms.attribute('protocol').value
      address = sms.attribute('address').value
      date = sms.attribute('date').value
      sms_type = sms.attribute('type').value
      subject = sms.attribute('subject').value
      body = sms.attribute('body').value
      toa = sms.attribute('toa').value
      sc_toa = sms.attribute('sc_toa').value
      service_center = sms.attribute('service_center').value
      read = sms.attribute('read').value
      status = sms.attribute('status').value
      locked = sms.attribute('locked').value
      date_sent = sms.attribute('date_sent').value
      begin
        sub_id = sms.attribute('sub_id').value
      rescue
        sub_id = -1
      end
      readable_date = sms.attribute('readable_date').value
      contact_name = sms.attribute('contact_name').value
      if AndroidSms.where(date: date, address: address, body: body).first.nil?
        AndroidSms.create(protocol: protocol, address: address, date: date, sms_type: sms_type, subject: subject, body: body, toa: toa, sc_toa: sc_toa, service_center: service_center, read: read, status: status, locked: locked, date_sent: date_sent, sub_id: sub_id, readable_date: readable_date, contact_name: contact_name)
      end
    end
    page.css('smses mms').each do |mms|
      date = mms.attribute('date').value.to_i
      # Speedup - if you assume two messages never occur at the same timestamp, we can avoid the need to slowly canonicalize
      # XML if we already have something at that timestamp. Disable for initial import, but subsequent imports can bypass scanning old records.
      next if !AndroidMms.where(date: date).first.nil?

      xml = mms.canonicalize
      xml_sha256 = Digest::SHA256.hexdigest(xml)
      puts xml_sha256
      if AndroidMms.where(xml_sha256: xml_sha256).first.nil?
        address = mms.attr('address')
        begin
          date = mms.attr('date')
          readable_date = mms.attr('readable_date')
          contact_name = mms.attr('contact_name')
          sms_type = mms.attr('msg_box')
        rescue
          binding.irb
        end

        body = ""
        mms.css('parts part').each do |part|
          if part.attr('ct') == 'application/smil'
            body += ""
          elsif part.attr('ct') == 'image/jpeg'
            body += "<img src=\"data:image/jpeg;base64,#{part.attr('data')}\" />"
          elsif part.attr('ct') == 'image/png'
            body += "<img src=\"data:image/png;base64,#{part.attr('data')}\" />"
          elsif part.attr('ct') == 'text/plain'
            body += part.attr('text')
          elsif ['video/3gpp', 'text/x-vCard', 'audio/amr', 'image/heic'].include?(part.attr('ct'))
            body += "Unsupported File Type: (#{part.attr('ct')})"
          elsif part.attr('text')
            puts "Unknown Type - #{part.attr('ct')}"
          end
        end

        enabled = false
        if mms.attr('correlation_tag') == "null"
          enabled = true
        end

        AndroidMms.create(xml_sha256: xml_sha256, xml: xml, address: address, date: date, readable_date: readable_date, contact_name: contact_name, sms_type: sms_type, body: body, enabled: enabled)
      end
    end
  rescue => e
    puts e.backtrace[0..10].join("\n\t").sub("\n\t", ": #{e}#{e.class ? " (#{e.class})" : ''}\n\t")
    errors = true
    puts "Error :("
  end
  if File.exist?(filename) && errors == false
    puts "Deleting file #{filename}"
    File.delete(filename)
  end
end

AndroidMms.where(enabled: true).find_each do |a|
  c = AndroidMms.where(id: a.id).first
  next if !c.enabled
  main_xml = Nokogiri::XML(c.xml)
  main_xml.css('mms')[0].attributes['readable_date'].value = ""
  if main_xml.css('mms')[0].attributes['sim_imsi']
    main_xml.css('mms')[0].delete('sim_imsi')
  end
  if main_xml.css('mms')[0].attributes['_id']
    main_xml.css('mms')[0].delete('_id')
  end
  if main_xml.css('mms')[0].attributes['correlation_tag']
    main_xml.css('mms')[0].delete('correlation_tag')
  end
  #Presumed duplicate
  AndroidMms.where(date: c.date, enabled: true).where.not(id: c.id).find_each do |b|
    puts "Duplicates? #{c.id} vs #{b.id}"
    dupe_xml = Nokogiri::XML(b.xml)
    dupe_xml.css('mms')[0].attributes['readable_date'].value = ""
    if dupe_xml.css('mms')[0].attributes['sim_imsi']
      dupe_xml.css('mms')[0].delete('sim_imsi')
    end
    if dupe_xml.css('mms')[0].attributes['_id']
      dupe_xml.css('mms')[0].delete('_id')
    end
    if dupe_xml.css('mms')[0].attributes['correlation_tag']
      dupe_xml.css('mms')[0].delete('correlation_tag')
    end
    if main_xml.to_s == dupe_xml.to_s
      b.update(enabled: false)
    else
      puts "XML mismatch"
    end
    if c.body == b.body
      b.update(enabled: false)
    end
  end
end

