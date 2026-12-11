' RoosterTV build configuration.
'
' The channel is the RoosterTV build of the Nuvio Roku client: it signs in to a
' RoosterTV account, keeps playlists and sports follows in that account, and
' reads its catalog through the RoosterTV backend. Override any value with the
' same key in the channel manifest if a build must point somewhere else.

function Config_NuvioServer() as string
    return "https://uqdjzfhirvhkyohhgyqf.supabase.co"
end function

function Config_NuvioWeb() as string
    return "https://roostertv-app.nolanslab.cc"
end function

function Config_NuvioKey() as string
    return "eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJpc3MiOiJzdXBhYmFzZSIsInJlZiI6InVxZGp6ZmhpcnZoa3lvaGhneXFmIiwicm9sZSI6ImFub24iLCJpYXQiOjE3OTY1OTQ4NDYsImV4cCI6MjExMjE3MDg0Nn0.CltQkWAuVsGbXN8M37ugICsv5bDxUxLRJ383I73Dk0M"
end function

function Config_RoosterPortal() as string
    return "https://roostertv.nolanslab.cc"
end function

function Config_Brand() as string
    return "RoosterTV"
end function

function Config_TmdbKey() as string
    return ""
end function

function Config_TraktClientId() as string
    return ""
end function

function Config_TraktClientSecret() as string
    return ""
end function

function Config_SimklClientId() as string
    return ""
end function

function Config_MdbClientId() as string
    return ""
end function
