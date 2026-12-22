document.querySelector('button').onclick=async()=>{
  const ok=await browser.runtime.sendMessage('return')
  if(!ok)history.back()
}
