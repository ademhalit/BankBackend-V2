(() => {
  const modalInstances = new WeakMap(), tabInstances = new WeakMap();
  class Modal {
    constructor(el) { this.el=el; modalInstances.set(el,this); }
    static getInstance(el){return modalInstances.get(el)||null;}
    show(){this.previous=document.activeElement;this.el.classList.add('show');this.el.setAttribute('aria-modal','true');this.el.setAttribute('role','dialog');document.body.style.overflow='hidden';this.el.querySelector('.btn-close')?.focus();}
    hide(){this.el.classList.remove('show');this.el.removeAttribute('aria-modal');document.body.style.overflow='';this.previous?.focus();}
  }
  class Tab {
    constructor(el){this.el=el;tabInstances.set(el,this);}
    static getInstance(el){return tabInstances.get(el)||null;}
    show(){const nav=this.el.closest('.nav');nav?.querySelectorAll('[data-bs-target]').forEach(b=>{b.classList.remove('active');b.setAttribute('aria-selected','false');document.querySelector(b.dataset.bsTarget)?.classList.remove('active','show');});this.el.classList.add('active');this.el.setAttribute('aria-selected','true');document.querySelector(this.el.dataset.bsTarget)?.classList.add('active','show');}
  }
  window.bootstrap={Modal,Tab};
  document.addEventListener('click',e=>{const close=e.target.closest('[data-bs-dismiss="modal"]');if(close)Modal.getInstance(close.closest('.modal'))?.hide();const tab=e.target.closest('[data-bs-toggle="tab"]');if(tab){e.preventDefault();(Tab.getInstance(tab)||new Tab(tab)).show();}if(e.target.classList.contains('modal'))Modal.getInstance(e.target)?.hide();});
  document.addEventListener('keydown',e=>{const el=document.querySelector('.modal.show');if(!el)return;if(e.key==='Escape')Modal.getInstance(el)?.hide();if(e.key==='Tab'){const items=[...el.querySelectorAll('button:not(:disabled),input:not([type="hidden"]),select,a[href]')].filter(x=>x.getClientRects().length);if(!items.length)return;const first=items[0],last=items.at(-1);if(e.shiftKey&&document.activeElement===first){e.preventDefault();last.focus();}else if(!e.shiftKey&&document.activeElement===last){e.preventDefault();first.focus();}}});
  class Chart {
    constructor(context,config){this.ctx=context;this.canvas=context.canvas;this.config=config;this.resize=new ResizeObserver(()=>this.draw());this.resize.observe(this.canvas.parentElement);this.draw();}
    destroy(){this.resize.disconnect();this.ctx.clearRect(0,0,this.canvas.width,this.canvas.height);}
    draw(){
      const c=this.canvas,ctx=this.ctx,w=c.parentElement.clientWidth,h=c.parentElement.clientHeight;if(!w||!h)return;
      const ratio=window.devicePixelRatio||1;c.width=w*ratio;c.height=h*ratio;ctx.setTransform(ratio,0,0,ratio,0,0);ctx.clearRect(0,0,w,h);ctx.font='12px Segoe UI, Arial';ctx.fillStyle='#62748a';
      const {labels,datasets}=this.config.data,ds=datasets[0],values=ds.data.map(Number);
      if(this.config.type==='doughnut'){
        const total=values.reduce((a,b)=>a+b,0)||1;const cx=w/2,cy=(h-40)/2,r=Math.max(20,Math.min(w/2-18,(h-45)/2-5));let a=-Math.PI/2;
        values.forEach((v,i)=>{const end=a+2*Math.PI*v/total;ctx.beginPath();ctx.arc(cx,cy,r-13,a,end);ctx.strokeStyle=ds.backgroundColor[i]||'#dce5eb';ctx.lineWidth=24;ctx.stroke();a=end;});
        ctx.fillStyle='#233a4e';ctx.font='600 15px Segoe UI';ctx.textAlign='center';ctx.fillText(values.length===1?'İşlem yok':'Gelir / gider',cx,cy+5);
        const legend=labels.filter(Boolean);legend.forEach((l,i)=>{const x=w*(i+.5)/legend.length;ctx.fillStyle=ds.backgroundColor[i]||'#dce5eb';ctx.fillRect(x-42,h-16,8,8);ctx.fillStyle='#62748a';ctx.font='11px Segoe UI';ctx.fillText(l,x+4,h-8);});
      } else {
        const L=38,R=w-18,T=24,B=h-30,plot=R-L,max=Math.max(1,...values),top=Math.ceil(max/4)*4;
        ctx.textAlign='right';ctx.font='11px Segoe UI';
        for(let i=0;i<=4;i++){const y=B-(B-T)*i/4;ctx.strokeStyle='#e7edf3';ctx.lineWidth=1;ctx.beginPath();ctx.moveTo(L,y);ctx.lineTo(R,y);ctx.stroke();ctx.fillStyle='#718398';ctx.fillText(String(top*i/4),L-8,y+4);}
        const pts=values.map((v,i)=>[L+plot*i/Math.max(1,values.length-1),B-(B-T)*v/top]);
        ctx.beginPath();ctx.moveTo(pts[0][0],B);pts.forEach(p=>ctx.lineTo(...p));ctx.lineTo(pts.at(-1)[0],B);ctx.closePath();const g=ctx.createLinearGradient(0,T,0,B);g.addColorStop(0,'#087f8338');g.addColorStop(1,'#087f8305');ctx.fillStyle=g;ctx.fill();
        ctx.beginPath();pts.forEach((p,i)=>i?ctx.lineTo(...p):ctx.moveTo(...p));ctx.strokeStyle='#087f83';ctx.lineWidth=2.5;ctx.stroke();
        pts.forEach(([x,y],i)=>{ctx.beginPath();ctx.arc(x,y,3.7,0,Math.PI*2);ctx.fillStyle='#087f83';ctx.fill();ctx.textAlign='center';ctx.fillStyle='#62748a';ctx.fillText(labels[i],x,B+18);});
      }
      c.setAttribute('role','img');c.setAttribute('aria-label',labels.map((l,i)=>l+': '+(values[i]??'')).join(', '));
    }
  }
  window.Chart=Chart;
})();
