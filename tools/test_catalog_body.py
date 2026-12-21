"""The account catalog wraps M3U text in JSON; raw provider lists stay raw."""
from pathlib import Path
import re,subprocess,tempfile,shutil,json
root=Path(__file__).resolve().parents[1]
util=(root/'components/Util.brs').read_text(encoding='utf-8')
helpers='\n'.join(re.search(r'(?ms)^function '+name+r'\(.*?^end function',util).group() for name in ['IsStr','Str_Of'])
source=(root/'components/Rooster.brs').read_text(encoding='utf-8')
body=re.search(r'(?ms)^function Rs_CatalogBody\(.*?^end function',source).group()
runner='''
sub Main()
    playlist="#EXTM3U"+Chr(10)+"#EXTINF:-1,Fixture TV"+Chr(10)+"https://fixture.test/watch.m3u8"
    wrapped=WRAPPED_FIXTURE
    if Rs_CatalogBody("m3u",{body:wrapped})<>playlist then print "FAIL wrapped account M3U"
    if Rs_CatalogBody("m3u",{body:wrapped,json:{text:playlist}})<>playlist then print "FAIL parsed account M3U"
    if Rs_CatalogBody("m3u",{body:playlist})<>playlist then print "FAIL raw playlist changed"
    if Rs_CatalogBody("live",{body:wrapped})<>wrapped then print "FAIL Xtream JSON changed"
    if Rs_CatalogBody("epg",{body:"<tv/>"})<>"<tv/>" then print "FAIL XML changed"
    if Rs_CatalogBody("m3u",{body:FormatJson({text:""})})<>"" then print "FAIL empty list"
    print "Account M3U JSON unwrap and raw/Xtream/EPG compatibility passed"
end sub
'''
payload=json.dumps({'text':'#EXTM3U\n#EXTINF:-1,Fixture TV\nhttps://fixture.test/watch.m3u8'})
runner=runner.replace('WRAPPED_FIXTURE','"'+payload.replace('"','""')+'"')
with tempfile.TemporaryDirectory(prefix='roku-catalog-body-') as folder:
    test=Path(folder)/'test.brs';test.write_text(helpers+'\n'+body+'\n'+runner,encoding='utf-8')
    result=subprocess.run([shutil.which('brs') or 'brs',str(test)],capture_output=True,text=True)
    print(result.stdout,end='');print(result.stderr,end='')
    assert result.returncode==0 and 'FAIL' not in result.stdout and 'compatibility passed' in result.stdout
