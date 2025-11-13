# Single-line setup: venv + Flask + PDF Unlock Web App
python3 -m venv ~/pdfunlock_venv && \
source ~/pdfunlock_venv/bin/activate && \
pip install --upgrade pip Flask pikepdf && \
mkdir -p ~/Desktop && cat > ~/Desktop/pdf_unlock_web.py <<'EOF'
#!/usr/bin/env python3
import os, io, tempfile, shutil, subprocess
from flask import Flask, request, render_template_string, send_file, flash, redirect, url_for

app = Flask(__name__)
app.secret_key = os.environ.get("FLASK_SECRET_KEY","change-this-secret")
app.config['MAX_CONTENT_LENGTH']=60*1024*1024

HTML="""<!doctype html>
<html lang="en">
<head>
<meta charset="utf-8">
<title>PDF Password Remover</title>
<style>
body{font-family:-apple-system,BlinkMacSystemFont,"Segoe UI",Roboto,Arial;background:#fff;margin:0;padding:0;}
.box{max-width:600px;margin:60px auto;padding:24px;border-radius:10px;border:2px solid #b71c1c;background:#fff;box-shadow:0 6px 20px rgba(0,0,0,0.06);}
h1{color:#b71c1c;text-align:center;margin:0 0 18px;}
label{color:#b71c1c;font-weight:700;display:block;margin-bottom:6px;}
input[type=file], input[type=password]{width:100%;padding:10px;border:1px solid #b71c1c;border-radius:6px;margin-bottom:14px}
button{width:100%;padding:12px;background:#b71c1c;color:#fff;border:none;border-radius:8px;font-weight:700;cursor:pointer}
.msg{margin-top:12px;text-align:center;color:#b71c1c}
.error{background:#fff0f0;color:#b71c1c;padding:10px;border-radius:6px;margin-top:12px}
.hint{font-size:13px;color:#666;margin-top:8px;text-align:center}
</style>
</head>
<body>
<div class="box">
<h1>PDF Password Remover</h1>
{% with messages = get_flashed_messages(with_categories=true) %}
{% if messages %}
{% for c,m in messages %}
<div class="{{ 'error' if c=='error' else 'msg' }}">{{ m }}</div>
{% endfor %}
{% endif %}
{% endwith %}
<form method="post" enctype="multipart/form-data">
<label>Upload PDF</label>
<input type="file" name="file" accept=".pdf" required>
<label>Password</label>
<input type="password" name="password" placeholder="PDF password" required>
<button type="submit">Remove Password</button>
</form>
<div class="hint">Files limited to {{max_mb}} MB. Temporary files deleted after processing.</div>
</div>
</body>
</html>"""

def qpdf_available(): return shutil.which("qpdf") is not None
def try_qpdf_decrypt(password,in_path,out_path):
 try: subprocess.run(["qpdf",f"--password={password}","--decrypt",in_path,out_path],stdout=subprocess.PIPE,stderr=subprocess.PIPE,check=True,timeout=30); return True,None
 except subprocess.CalledProcessError as e: return False,(e.stderr.decode(errors='replace') or str(e))
 except Exception as e: return False,str(e)

def try_pikepdf_decrypt(password,input_bytes):
 try: import pikepdf
 except Exception: return False,None,"pikepdf not installed"
 try:
     in_stream=io.BytesIO(input_bytes)
     out_stream=io.BytesIO()
     with pikepdf.Pdf.open(in_stream,password=password) as pdf: pdf.save(out_stream)
     out_stream.seek(0)
     return True,out_stream.read(),None
 except pikepdf._qpdf.PasswordError: return False,None,"Incorrect password"
 except Exception as e: return False,None,str(e)

@app.route("/",methods=["GET","POST"])
def index():
 if request.method=="GET": return render_template_string(HTML,max_mb=(app.config['MAX_CONTENT_LENGTH']//(1024*1024)))
 if 'file' not in request.files: flash("No file uploaded","error"); return redirect(url_for('index'))
 f=request.files['file']; pwd=request.form.get('password','')
 if not f or f.filename=="": flash("No file selected","error"); return redirect(url_for('index'))
 if not f.filename.lower().endswith(".pdf"): flash("Only PDF files allowed","error"); return redirect(url_for('index'))
 data=f.read()
 if qpdf_available():
     tmpd=tempfile.mkdtemp(prefix="pdfunlock-")
     try:
         in_path=os.path.join(tmpd,"in.pdf"); out_path=os.path.join(tmpd,"out.pdf")
         with open(in_path,"wb") as fh: fh.write(data)
         ok,err=try_qpdf_decrypt(pwd,in_path,out_path)
         if ok and os.path.exists(out_path): return send_file(out_path,as_attachment=True,download_name=f.filename.replace(".pdf","_unlocked.pdf"),mimetype="application/pdf")
     finally: shutil.rmtree(tmpd,ignore_errors=True)
 ok,out_bytes,err=try_pikepdf_decrypt(pwd,data)
 if ok: return send_file(io.BytesIO(out_bytes),as_attachment=True,download_name=f.filename.replace(".pdf","_unlocked.pdf"),mimetype="application/pdf")
 flash("Failed to unlock PDF: "+(err or "unknown error"),"error"); return redirect(url_for('index'))

@app.errorhandler(413)
def too_large(e): flash("File too large","error"); return redirect(url_for('index'))

if __name__=="__main__":
 print("Starting PDF Unlock web server on http://127.0.0.1:5000")
 app.run(host="127.0.0.1",port=5000)
EOF

chmod +x ~/Desktop/pdf_unlock_web.py
echo "Web server ready. Opening browser at http://127.0.0.1:5000 ..."
python3 ~/Desktop/pdf_unlock_web.py
