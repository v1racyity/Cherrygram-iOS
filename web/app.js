const chats=[
{id:"news",name:"Cherrygram News",letter:"✦",color:"pink",time:"12:45",preview:"Добро пожаловать в Cherrygram ✨",messages:[["Добро пожаловать в Cherrygram Web! Это демонстрационный интерфейс.",false,"12:44"],["Здесь мы постепенно соберём веб-клиент.",false,"12:45"]]},
{id:"saved",name:"Избранное",letter:"★",color:"blue",time:"Вчера",preview:"Личное пространство",messages:[["Это твоё локальное избранное в демо-режиме.",false,"Вчера"]]},
{id:"design",name:"Design Team",letter:"D",color:"gold",time:"Пн",preview:"Новый интерфейс выглядит отлично!",messages:[["Новый интерфейс выглядит отлично!",false,"Пн"]]},
{id:"alex",name:"Alex Morgan",letter:"A",color:"",time:"Вс",preview:"Увидимся позже 👋",messages:[["Увидимся позже 👋",false,"Вс"]]}
];
let active=null;const $=id=>document.getElementById(id);
function renderChats(){const q=$("searchInput").value.toLowerCase();$("chatList").innerHTML=chats.filter(c=>(c.name+" "+c.preview).toLowerCase().includes(q)).map(c=>`<button class="chat ${active===c.id?"active":""}" data-id="${c.id}"><div class="avatar ${c.color}">${c.letter}</div><div class="chat-copy"><div class="chat-line"><b>${c.name}</b><time>${c.time}</time></div><span class="chat-preview">${c.preview}</span></div></button>`).join("");document.querySelectorAll(".chat").forEach(el=>el.addEventListener("click",()=>openChat(el.dataset.id)))}
function openChat(id){active=id;const c=chats.find(x=>x.id===id);$("welcome").classList.add("hidden");$("conversation").classList.remove("hidden");$("topName").textContent=c.name;$("topStatus").textContent="Демонстрационный чат · офлайн";$("messages").innerHTML=c.messages.map(m=>bubble(m[0],m[1],m[2])).join("");renderChats();$("sidebar").classList.remove("open")}
function bubble(text,mine,time){return `<div class="bubble ${mine?"mine":""}">${escapeHTML(text)}<small>${time}</small></div>`}
function escapeHTML(s){return s.replace(/[&<>"']/g,c=>({"&":"&amp;","<":"&lt;",">":"&gt;",'"':"&quot;","'":"&#39;"}[c]))}
$("searchInput").addEventListener("input",renderChats);
$("composer").addEventListener("submit",e=>{e.preventDefault();const input=$("messageInput"),value=input.value.trim();if(!value||!active)return;const c=chats.find(x=>x.id===active);c.messages.push([value,true,new Date().toLocaleTimeString("ru-RU",{hour:"2-digit",minute:"2-digit"})]);c.preview=value;$("messages").innerHTML=c.messages.map(m=>bubble(m[0],m[1],m[2])).join("");$("messages").scrollTop=$("messages").scrollHeight;input.value="";toast("Сообщение сохранено только в демо-интерфейсе")});
$("menuBtn").onclick=()=>$("sidebar").classList.add("open");$("closeSidebar").onclick=()=>$("sidebar").classList.remove("open");
$("newChat").onclick=()=>toast("Создание реальных чатов появится после подключения Telegram API");
$("settingsBtn").onclick=()=>toast("Настройки аккаунта добавим на следующем этапе");
$("moreBtn").onclick=()=>toast("Cherrygram Web · Preview");
$("attachBtn").onclick=()=>toast("Вложения пока недоступны в демо-режиме");
let toastTimer;function toast(t){$("toast").textContent=t;$("toast").classList.add("show");clearTimeout(toastTimer);toastTimer=setTimeout(()=>$("toast").classList.remove("show"),2600)}
renderChats();