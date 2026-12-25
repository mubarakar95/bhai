(() => {
  'use strict';

  const DAY = 86400000;
  const NOTICE_DAYS = 30;
  const METHODS = ['UPI', 'Cash', 'Bank transfer'];

  let data = null;
  let tab = 'home';
  let peopleSearch = '';
  let peopleFilter = 'all';
  let billSearch = '';
  let billMonth = 'all';
  let usageSearch = '';
  let usageFilter = 'all';
  let usagePerson = null; // The id of the customer whose usage is open.

  // ---------- Building the page ----------

  // Text always goes in as text, never as HTML: names and messages are typed by strangers.
  function h(tag, props, ...children) {
    const el = document.createElement(tag);
    for (const [key, value] of Object.entries(props || {})) {
      if (value === undefined || value === null || value === false) continue;
      if (key.startsWith('on')) el.addEventListener(key.slice(2), value);
      else if (key === 'class') el.className = value;
      else if (key === 'value') el.value = value;
      else el.setAttribute(key, value === true ? '' : value);
    }
    el.append(...children.flat().filter((c) => c !== null && c !== undefined && c !== false));
    return el;
  }

  const root = document.getElementById('app');

  function button(label, onclick, kind = 'primary', props = {}) {
    return h('button', { type: 'button', class: `btn ${kind}`, onclick, ...props }, label);
  }

  function link(label, href, kind = 'whatsapp') {
    return h('a', { class: `btn ${kind}`, href, target: '_blank', rel: 'noopener noreferrer' }, label);
  }

  function toast(message) {
    document.querySelector('.toast')?.remove();
    const el = h('div', { class: 'toast', role: 'status' }, message);
    document.body.append(el);
    setTimeout(() => el.remove(), 5000);
  }

  function dialog(title, ...body) {
    const el = h('dialog', { 'aria-label': title },
      h('div', { class: 'dialog-head' },
        h('h2', {}, title),
        h('button', { type: 'button', class: 'close', 'aria-label': 'Close', onclick: () => el.close() }, '✕')),
      ...body);
    el.addEventListener('close', () => el.remove());
    document.body.append(el);
    el.showModal();
    return el;
  }

  // ---------- Words, dates and money (always Indian time) ----------

  const dateFormat = new Intl.DateTimeFormat('en-GB', { timeZone: 'Asia/Kolkata', day: 'numeric', month: 'short', year: 'numeric' });
  const monthFormat = new Intl.DateTimeFormat('en-GB', { timeZone: 'Asia/Kolkata', month: 'long', year: 'numeric' });
  const shortMonthFormat = new Intl.DateTimeFormat('en-GB', { timeZone: 'Asia/Kolkata', month: 'short' });
  const isoDayFormat = new Intl.DateTimeFormat('en-CA', { timeZone: 'Asia/Kolkata', year: 'numeric', month: '2-digit', day: '2-digit' });
  const moneyFormat = new Intl.NumberFormat('en-IN', { style: 'currency', currency: 'INR', maximumFractionDigits: 2, minimumFractionDigits: 0 });

  const showDate = (d) => dateFormat.format(new Date(d));
  const isoDay = (d) => isoDayFormat.format(new Date(d));
  const money = (n) => moneyFormat.format(Number(n));
  const yearsText = (n) => (n === 1 ? '1 year' : `${n} years`);
  const count = (n, one, many) => `${n} ${n === 1 ? one : many}`;
  const billNo = (bill) => `BA-${String(bill.bill_no).padStart(4, '0')}`;

  function addYears(date, years) {
    const d = new Date(date);
    d.setFullYear(d.getFullYear() + years);
    return d;
  }

  function whatsappLink(mobile, text) {
    let digits = String(mobile || '').replace(/\D/g, '').replace(/^0+/, '');
    if (digits.length === 10) digits = `91${digits}`;
    if (digits.length < 11 || digits.length > 15) return null;
    return `https://wa.me/${digits}?text=${encodeURIComponent(text)}`;
  }

  function whatsappButton(label, mobile, text) {
    const href = whatsappLink(mobile, text);
    return href ? link(label, href) : h('span', { class: 'muted' }, 'No WhatsApp number');
  }

  const firstLine = (name) => `Hello ${name || 'there'} 🙏`;

  function requestMessage(person, years) {
    const plan = data.plans.find((p) => p.years === years);
    return `${firstLine(person.name)}\nThank you for asking about Bhai App Premium! 😊\n\n` +
      (plan
        ? `Your plan: ${yearsText(plan.years)}\nPrice: ${money(plan.price)}\n\n`
        : `${data.plans.map((p) => `${yearsText(p.years)}: ${money(p.price)}`).join('\n')}\n\n`) +
      'Once you have paid, please send a photo of the payment here and we will switch Premium on for you.';
  }

  function reminderMessage(person) {
    return `${firstLine(person.name)}\nYour Bhai App Premium ends on ${showDate(person.expires)}.\n\n` +
      'Renew it to keep your records safe online:\n' +
      `${data.plans.map((p) => `${yearsText(p.years)}: ${money(p.price)}`).join('\n')}\n\n` +
      'Just reply here with the plan you want. 😊';
  }

  function billMessage(bill) {
    return `${firstLine(bill.billed_name)}\nThank you for choosing Bhai App Premium! 😊\n\n` +
      `Bill number: ${billNo(bill)}\nPlan: ${yearsText(bill.duration_years)}\n` +
      `Paid: ${money(bill.amount_inr)} by ${bill.payment_method} on ${showDate(bill.paid_at)}\n` +
      `Premium until: ${showDate(bill.plan_until)}\n\nIf you need any help, just reply here.`;
  }

  function checkInMessage(person, usage) {
    return `${firstLine(person.name)}\nThis is Bhai App. ` +
      (usage.properties.length
        ? 'We have not seen you in the app for some time. Is everything all right?\n\n'
        : 'Would you like help adding your first rooms and bhais?\n\n') +
      'If anything is difficult, just reply here and we will help you. 😊';
  }

  function signInMessage(customer) {
    return `${firstLine(customer.name)}\nYour Bhai App account is ready! 😊\n\n` +
      `Email: ${customer.email}\nPassword: ${customer.password}\n\n` +
      'Get the app for Android: https://play.google.com/store/apps/details?id=com.bhaiapp.bhaiapp\n' +
      'Open Bhai App, type this email and password, and tap Sign In.\n' +
      'Please keep this message safe and do not share it. If you need any help, just reply here.';
  }

  function explain(error) {
    const message = String(error?.message || error);
    if (/invalid login/i.test(message)) return 'That email or password is not right.';
    if (/failed to fetch|network|load failed/i.test(message)) return 'No internet connection. Nothing was saved. Please try again.';
    if (/jwt|not authenticated/i.test(message)) return 'You have been signed out. Please sign in again.';
    return message;
  }

  // ---------- Where each person stands ----------

  function statusOf(person) {
    const bought = data.bills.some((b) => b.owner_id === person.id && b.status === 'paid');
    const left = person.expires ? new Date(person.expires) - Date.now() : null;
    if (person.plan === 'free' || (left !== null && left <= 0)) {
      const ended = person.plan !== 'free' && left !== null;
      return { kind: 'free', bought, text: ended ? `Plan ended ${showDate(person.expires)}` : 'Free plan' };
    }
    if (left === null) return { kind: 'premium', bought, text: 'Premium, no end date' };
    const days = Math.ceil(left / DAY);
    const kind = days <= NOTICE_DAYS ? 'ending' : bought ? 'premium' : 'gift';
    const what = bought ? 'Premium' : 'Free year';
    return {
      kind, bought, days,
      text: kind === 'ending'
        ? `${what} ends in ${count(days, 'day', 'days')}`
        : `${what} until ${showDate(person.expires)}`,
    };
  }

  const ICONS = { free: '○', premium: '✓', gift: '★', ending: '!', active: '✓', quiet: '!', away: '✕', never: '○' };
  function badge(status) {
    return h('span', { class: `badge ${status.kind}` },
      h('span', { 'aria-hidden': 'true' }, ICONS[status.kind]), ` ${status.text}`);
  }

  // ---------- How much each person uses the app ----------

  const ACTIVE_DAYS = 14;
  const AWAY_DAYS = 30;

  function daysAgo(date) {
    return Math.round((new Date(isoDay(Date.now())) - new Date(isoDay(date))) / DAY);
  }

  function ago(date) {
    const days = daysAgo(date);
    if (days <= 0) return 'Today';
    if (days === 1) return 'Yesterday';
    return days <= AWAY_DAYS ? `${days} days ago` : showDate(date);
  }

  // Free owners' records stay on their phone, so opening the app counts as use on its own.
  function activityOf(usage) {
    const last = [usage.opened, usage.last_record].filter(Boolean).sort((a, b) => new Date(b) - new Date(a))[0];
    if (!last) return { kind: 'never', text: 'Never used', last: 0 };
    const days = daysAgo(last);
    const [kind, text] = days <= ACTIVE_DAYS ? ['active', 'Active'] : days <= AWAY_DAYS ? ['quiet', 'Quiet'] : ['away', 'Not active'];
    return { kind, text, last: new Date(last).getTime() };
  }

  const total = (items, key) => items.reduce((sum, item) => sum + Number(item[key]), 0);

  // ---------- Signing in ----------

  function showSignIn(problem) {
    document.querySelectorAll('dialog').forEach((d) => d.close());
    data = null;
    const email = h('input', { type: 'email', id: 'email', autocomplete: 'username', required: true });
    const password = h('input', { type: 'password', id: 'password', autocomplete: 'current-password', required: true });
    const error = h('p', { class: 'error', role: 'alert' }, problem || '');
    const submit = h('button', { type: 'submit', class: 'btn primary wide' }, 'Sign in');
    root.replaceChildren(h('main', { class: 'signin' },
      h('form', {
        class: 'card',
        onsubmit: async (event) => {
          event.preventDefault();
          submit.disabled = true;
          error.textContent = '';
          try {
            await api.signIn(email.value.trim(), password.value);
            await refresh();
          } catch (e) {
            error.textContent = explain(e);
            submit.disabled = false;
          }
        },
      },
      h('img', { src: 'logo.png', alt: '', width: 57, height: 64 }),
      h('h1', {}, 'Payments and bills'),
      h('label', { for: 'email' }, 'Email'), email,
      h('label', { for: 'password' }, 'Password'), password,
      error, submit)));
    email.focus();
  }

  async function refresh() {
    try {
      data = await api.load();
    } catch (e) {
      if (e?.code === '42501' || /jwt/i.test(e?.message || '')) {
        await api.signOut();
        showSignIn(explain(e));
        return;
      }
      if (!data) {
        root.replaceChildren(h('main', { class: 'signin' }, h('div', { class: 'card' },
          h('p', {}, explain(e)), button('Try again', refresh))));
        return;
      }
      throw e;
    }
    render();
  }

  // ---------- Pages ----------

  const TABS = [['home', 'Home'], ['people', 'People'], ['usage', 'Usage'], ['bills', 'Bills']];

  function render() {
    const pages = { home: homePage, people: peoplePage, usage: usagePage, bills: billsPage };
    root.replaceChildren(
      h('header', { class: 'top' },
        h('div', { class: 'brand' }, h('img', { src: 'logo.png', alt: '', width: 32, height: 36 }), 'Bhai App'),
        h('nav', { 'aria-label': 'Pages' }, TABS.map(([id, label]) =>
          h('button', {
            type: 'button', class: 'tab', 'aria-current': id === tab ? 'page' : undefined,
            onclick: () => { tab = id; usagePerson = null; render(); window.scrollTo(0, 0); },
          }, label))),
        button('Sign out', async () => { await api.signOut(); showSignIn(); }, 'quiet')),
      h('main', {}, pages[tab]()));
  }

  function section(title, ...children) {
    return h('section', { class: 'card' }, h('h2', {}, title), ...children);
  }

  function homePage() {
    const thisMonth = monthFormat.format(new Date());
    const paid = data.bills.filter((b) => b.status === 'paid');
    const sum = (bills) => bills.reduce((total, b) => total + Number(b.amount_inr), 0);
    const all = data.people.map((person) => ({ person, status: statusOf(person) }));
    const customers = all.filter((x) => x.status.bought && x.status.kind !== 'free');
    const ending = all.filter((x) => x.status.kind === 'ending')
      .sort((a, b) => (b.status.bought - a.status.bought) || (b.person.properties - a.person.properties) || (a.status.days - b.status.days));

    return h('div', { class: 'stack' },
      h('div', { class: 'page-head' }, h('h1', {}, 'Payments'), button('Record a payment', () => choosePerson(), 'primary')),
      h('div', { class: 'tiles' },
        tile('Received this month', money(sum(paid.filter((b) => monthFormat.format(new Date(b.paid_at)) === thisMonth))), thisMonth),
        tile('Received in total', money(sum(paid)), count(paid.length, 'bill', 'bills')),
        tile('People with a paid plan', String(customers.length), `of ${count(data.people.length, 'account', 'accounts')}`)),
      section(`Asked for a plan (${data.requests.length})`,
        data.requests.length === 0
          ? h('p', { class: 'muted' }, 'No one is waiting. When someone picks a plan in the app, they appear here.')
          : h('ul', { class: 'rows' }, data.requests.map(requestRow))),
      section(`Ending in the next ${NOTICE_DAYS} days (${ending.length})`,
        ending.length === 0
          ? h('p', { class: 'muted' }, 'No plans are about to end.')
          : [
            h('ul', { class: 'rows' }, ending.slice(0, 5).map(({ person, status }) =>
              h('li', { class: 'row' }, who(person), badge(status),
                h('div', { class: 'actions' },
                  whatsappButton('Remind on WhatsApp', person.mobile, reminderMessage(person)),
                  button('Record payment', () => recordPayment(person), 'secondary'))))),
            ending.length > 5 && button(`See all ${ending.length}`, () => { tab = 'people'; peopleFilter = 'ending'; peopleSearch = ''; render(); }, 'quiet'),
          ]));
  }

  function tile(label, value, note) {
    return h('div', { class: 'card tile' }, h('div', { class: 'tile-label' }, label),
      h('div', { class: 'tile-value' }, value), h('div', { class: 'muted' }, note));
  }

  function who(person) {
    return h('div', { class: 'who' }, h('strong', {}, person.name || 'No name'),
      h('span', { class: 'muted' }, [person.mobile, person.email].filter(Boolean).join(' · ')));
  }

  function requestRow(request) {
    const person = data.people.find((p) => p.id === request.owner_id);
    const years = data.plans.find((p) => request.message.includes(p.plan_id))?.years;
    const contact = person || { name: request.name, mobile: request.contact };
    return h('li', { class: 'row' },
      person ? who(person) : h('div', { class: 'who' }, h('strong', {}, request.name), h('span', { class: 'muted' }, request.contact)),
      h('div', { class: 'wants' }, years ? `Wants ${yearsText(years)}` : request.message,
        h('span', { class: 'muted' }, `Asked ${showDate(request.created_at)}`)),
      h('div', { class: 'actions' },
        whatsappButton('WhatsApp', contact.mobile, requestMessage(contact, years)),
        person && button('Record payment', () => recordPayment(person, years), 'primary'),
        button('Remove', () => confirmDialog(
          `Remove ${contact.name || 'this request'} from the list?`,
          'Use this when they decided not to buy. Their account is not changed.',
          'Remove', () => api.closeRequest(request.id), 'Removed from the list.'), 'quiet')));
  }

  const FILTERS = [
    ['all', 'Everyone', () => true],
    ['paid', 'Paid plan', (s) => s.bought && s.kind !== 'free'],
    ['ending', 'Ending soon', (s) => s.kind === 'ending'],
    ['gift', 'Free year', (s) => !s.bought && s.kind !== 'free'],
    ['free', 'Free plan', (s) => s.kind === 'free'],
  ];

  function matches(person, search) {
    const text = search.trim().toLowerCase();
    if (!text) return true;
    const digits = text.replace(/\D/g, '');
    return [person.name, person.business, person.email].some((v) => (v || '').toLowerCase().includes(text)) ||
      (digits.length >= 3 && (person.mobile || '').replace(/\D/g, '').includes(digits));
  }

  function searchBox(label, value, oninput) {
    return h('input', { type: 'search', class: 'search', placeholder: label, 'aria-label': label, value, oninput: (e) => oninput(e.target.value) });
  }

  // Owners who really use the app come first; most accounts have never added a property.
  const byUse = (a, b) => (b.properties > 0) - (a.properties > 0) || (a.name || '').localeCompare(b.name || '');

  function peoplePage() {
    const list = h('ul', { class: 'rows' });
    const found = h('p', { class: 'muted' });
    const draw = () => {
      const test = FILTERS.find(([id]) => id === peopleFilter)[2];
      const shown = data.people.filter((p) => matches(p, peopleSearch) && test(statusOf(p))).sort(byUse);
      found.textContent = count(shown.length, 'person', 'people');
      list.replaceChildren(...shown.map((person) => h('li', {},
        h('button', { type: 'button', class: 'row click person', onclick: () => showPerson(person) },
          who(person),
          h('span', { class: 'muted' }, person.properties ? count(person.properties, 'property', 'properties') : 'Nothing added yet'),
          badge(statusOf(person))))));
    };
    draw();
    return h('div', { class: 'stack' },
      h('div', { class: 'page-head' }, h('h1', {}, 'People'), button('Add customer', () => addCustomer())),
      searchBox('Search by name, phone or email', peopleSearch, (v) => { peopleSearch = v; draw(); }),
      h('div', { class: 'chips', role: 'group', 'aria-label': 'Show' }, FILTERS.map(([id, label]) =>
        h('button', {
          type: 'button', class: 'chip', 'aria-pressed': String(id === peopleFilter),
          onclick: () => { peopleFilter = id; render(); },
        }, label))),
      h('section', { class: 'card' }, found, list));
  }

  const USAGE_FILTERS = [
    ['all', 'Everyone', () => true],
    ['active', 'Active', (x) => x.activity.kind === 'active'],
    ['quiet', 'Quiet', (x) => x.activity.kind === 'quiet'],
    ['away', 'Not active', (x) => x.activity.kind === 'away'],
    ['never', 'Never used', (x) => x.activity.kind === 'never'],
    ['empty', 'Added nothing', (x) => x.usage.properties.length === 0],
  ];

  function usagePage() {
    if (!data.usage) {
      return h('div', { class: 'stack' }, h('h1', {}, 'Usage'),
        h('section', { class: 'card' }, h('p', { class: 'error', role: 'alert' }, `The usage numbers could not be loaded. ${explain(data.usageError)}`),
          button('Try again', () => refresh().catch((e) => toast(explain(e))), 'secondary')));
    }
    const everyone = data.usage.map((usage) => ({ usage, person: data.people.find((p) => p.id === usage.id), activity: activityOf(usage) }))
      .filter((x) => x.person);
    const open = everyone.find((x) => x.person.id === usagePerson);
    if (open) return usageDetails(open);

    const properties = everyone.flatMap((x) => x.usage.properties);
    const active = everyone.filter((x) => x.activity.kind === 'active').length;
    const list = h('ul', { class: 'rows' });
    const found = h('p', { class: 'muted' });
    const draw = () => {
      const test = USAGE_FILTERS.find(([id]) => id === usageFilter)[2];
      // Last used first; people who never used it come at the end.
      const shown = everyone.filter((x) => matches(x.person, usageSearch) && test(x))
        .sort((a, b) => b.activity.last - a.activity.last || (a.person.name || '').localeCompare(b.person.name || ''));
      found.textContent = count(shown.length, 'person', 'people');
      list.replaceChildren(...shown.map((x) => h('li', {},
        h('button', { type: 'button', class: 'row click usage', onclick: () => openUsage(x.person) },
          who(x.person),
          h('div', { class: 'who' },
            h('strong', {}, x.usage.properties.length
              ? `${count(total(x.usage.properties, 'rooms'), 'room', 'rooms')}, ${count(total(x.usage.properties, 'staying'), 'bhai', 'bhais')}`
              : 'Nothing added yet'),
            h('span', { class: 'muted' }, x.activity.last ? `Last used: ${ago(x.activity.last)}` : `Joined ${showDate(x.person.joined)}`)),
          badge(x.activity)))));
    };
    draw();
    return h('div', { class: 'stack' },
      h('h1', {}, 'Usage'),
      h('div', { class: 'tiles' },
        tile('Active customers', String(active), `of ${everyone.length}, used in the last ${ACTIVE_DAYS} days`),
        tile('Rooms', String(total(properties, 'rooms')), `in ${count(properties.length, 'property', 'properties')}`),
        tile('Bhais staying now', String(total(properties, 'staying')), 'saved online, all customers')),
      searchBox('Search by name, phone or email', usageSearch, (v) => { usageSearch = v; draw(); }),
      h('div', { class: 'chips', role: 'group', 'aria-label': 'Show' }, USAGE_FILTERS.map(([id, label, test]) =>
        h('button', {
          type: 'button', class: 'chip', 'aria-pressed': String(id === usageFilter),
          onclick: () => { usageFilter = id; render(); },
        }, `${label} (${everyone.filter(test).length})`))),
      h('p', { class: 'muted' }, `Active: used in the last ${ACTIVE_DAYS} days. Quiet: ${ACTIVE_DAYS + 1} to ${AWAY_DAYS} days ago. Not active: longer than ${AWAY_DAYS} days ago.`),
      h('section', { class: 'card' }, found, list));
  }

  function openUsage(person) {
    tab = 'usage';
    usagePerson = person.id;
    render();
    window.scrollTo(0, 0);
  }

  function usageDetails({ person, usage, activity }) {
    const { properties, months } = usage;
    const rooms = total(properties, 'rooms');
    const staying = total(properties, 'staying');
    const free = statusOf(person).kind === 'free';
    return h('div', { class: 'stack' },
      h('div', {}, button('← All customers', () => { usagePerson = null; render(); window.scrollTo(0, 0); }, 'secondary')),
      h('div', { class: 'page-head' },
        h('div', { class: 'who' }, h('h1', {}, person.name || 'No name'),
          h('span', { class: 'muted' }, [person.business, person.mobile, person.email].filter(Boolean).join(' · '))),
        h('div', { class: 'actions' },
          whatsappButton('WhatsApp', person.mobile, activity.kind === 'active' && properties.length ? `${firstLine(person.name)}\n` : checkInMessage(person, usage)),
          button('Plan and bills', () => showPerson(person), 'secondary'))),
      h('div', { class: 'actions' }, badge(activity), badge(statusOf(person))),
      free && h('p', { class: 'note' }, 'On the free plan, new rooms and bhais stay on their phone. The numbers below can be old, but "Last opened" is still right.'),
      h('div', { class: 'tiles' },
        tile('Last opened', usage.opened ? ago(usage.opened) : 'Never', usage.opened ? 'the app or the web app' : 'no sign-in found'),
        tile('Last new record', usage.last_record ? ago(usage.last_record) : 'None', 'room, bhai or payment'),
        tile('Joined', showDate(person.joined), count(properties.length, 'property', 'properties')),
        tile('Rooms', String(rooms), `${total(properties, 'rooms_used')} with someone staying`),
        tile('Bhais staying now', String(staying), `${total(properties, 'beds')} beds in total`),
        tile('All bhais so far', String(usage.guests), `${count(usage.payments, 'payment', 'payments')} recorded`)),
      h('div', { class: 'charts' },
        section('New bhais each month', monthChart(months, 'guests')),
        section('Payments recorded each month', monthChart(months, 'payments'))),
      section(`Properties (${properties.length})`,
        properties.length
          ? h('ul', { class: 'rows' }, properties.map((p) => h('li', { class: 'row' },
            h('div', { class: 'who' }, h('strong', {}, p.name), h('span', { class: 'muted' }, p.city)),
            h('span', {}, count(p.rooms, 'room', 'rooms')),
            h('strong', {}, `${count(p.staying, 'bhai', 'bhais')} staying`))))
          : h('p', { class: 'muted' }, 'Nothing added yet.')));
  }

  // One column for each month, with its number on top, so nothing hides behind a hover.
  function monthChart(months, key) {
    const most = Math.max(...months.map((m) => m[key]));
    if (!most) return h('p', { class: 'muted' }, `None in the last ${months.length} months.`);
    return h('ol', { class: 'columns' }, months.map((m) => {
      const bar = h('span', { class: 'column', 'aria-hidden': 'true' });
      bar.style.height = `${(m[key] / most) * 120}px`;
      const day = new Date(`${m.month}-15T12:00:00+05:30`);
      return h('li', {}, h('strong', {}, String(m[key])), bar, h('span', { class: 'muted' }, shortMonthFormat.format(day)));
    }));
  }

  function billRow(bill) {
    return h('li', {}, h('button', { type: 'button', class: 'row click', onclick: () => showBill(bill) },
      h('div', { class: 'who' }, h('strong', {}, bill.billed_name || 'No name'),
        h('span', { class: 'muted' }, `${billNo(bill)} · ${showDate(bill.paid_at)}`)),
      h('span', {}, `${yearsText(bill.duration_years)}, ${bill.payment_method}`),
      h('span', { class: `amount ${bill.status}` }, money(bill.amount_inr),
        bill.status === 'cancelled' && h('span', { class: 'cancelled-note' }, '✕ Cancelled'))));
  }

  function billsPage() {
    const months = [...new Set(data.bills.map((b) => isoDay(b.paid_at).slice(0, 7)))].sort().reverse();
    const list = h('ul', { class: 'rows' });
    const total = h('p', { class: 'total' });
    const shown = () => data.bills.filter((b) =>
      (billMonth === 'all' || isoDay(b.paid_at).startsWith(billMonth)) &&
      (matches({ name: b.billed_name, mobile: b.billed_mobile, email: b.billed_email }, billSearch) ||
        billNo(b).toLowerCase().includes(billSearch.trim().toLowerCase())));
    const draw = () => {
      const bills = shown();
      const paid = bills.filter((b) => b.status === 'paid');
      total.textContent = `${count(paid.length, 'bill', 'bills')}, ${money(paid.reduce((t, b) => t + Number(b.amount_inr), 0))}`;
      list.replaceChildren(...bills.map(billRow));
      if (!bills.length) list.append(h('li', { class: 'muted' }, data.bills.length ? 'No bills match.' : 'No bills yet. Record a payment to make the first one.'));
    };
    draw();
    return h('div', { class: 'stack' },
      h('div', { class: 'page-head' }, h('h1', {}, 'Bills'),
        button('Download list for Excel', () => downloadCsv(shown()), 'secondary', { disabled: !data.bills.length })),
      h('div', { class: 'filters' },
        searchBox('Search by name, phone or bill number', billSearch, (v) => { billSearch = v; draw(); }),
        h('select', { 'aria-label': 'Month', onchange: (e) => { billMonth = e.target.value; draw(); } },
          h('option', { value: 'all' }, 'All months'),
          months.map((m) => h('option', { value: m, selected: m === billMonth }, monthFormat.format(new Date(`${m}-15T12:00:00+05:30`)))))),
      h('section', { class: 'card' }, total, list));
  }

  function downloadCsv(bills) {
    // A leading = + - @ would run as a formula in Excel, and names are typed by strangers.
    const cell = (v) => {
      const text = String(v ?? '');
      return `"${(/^[=+\-@\t\r]/.test(text) ? `'${text}` : text).replace(/"/g, '""')}"`;
    };
    const rows = [['Bill number', 'Payment date', 'Name', 'Phone', 'Email', 'Plan', 'Amount (Rs)', 'Paid by', 'Reference', 'Premium until', 'Status'],
      ...bills.map((b) => [billNo(b), isoDay(b.paid_at), b.billed_name, b.billed_mobile, b.billed_email, yearsText(b.duration_years),
        b.amount_inr, b.payment_method, b.payment_reference, isoDay(b.plan_until), b.status === 'paid' ? 'Paid' : 'Cancelled'])];
    const blob = new Blob([`\ufeff${rows.map((r) => r.map(cell).join(',')).join('\r\n')}`], { type: 'text/csv;charset=utf-8' });
    const a = h('a', { href: URL.createObjectURL(blob), download: `bhai-app-bills-${isoDay(Date.now())}.csv` });
    a.click();
    setTimeout(() => URL.revokeObjectURL(a.href), 1000);
  }

  // ---------- Dialogs ----------

  function confirmDialog(title, text, action, run, done) {
    const error = h('p', { class: 'error', role: 'alert' });
    const go = button(action, async () => {
      go.disabled = true;
      error.textContent = '';
      try {
        await run();
      } catch (e) {
        error.textContent = explain(e);
        go.disabled = false;
        return;
      }
      document.querySelectorAll('dialog').forEach((d) => d.close());
      try {
        await refresh();
        toast(done);
      } catch (e) {
        toast(`${done} The lists could not be updated. Reload the page.`);
      }
    }, 'danger');
    const el = dialog(title, h('p', {}, text), error,
      h('div', { class: 'actions end' }, button('Go back', () => el.close(), 'secondary'), go));
  }

  function choosePerson() {
    const list = h('ul', { class: 'rows' });
    const draw = (search) => {
      const shown = data.people.filter((p) => matches(p, search)).sort(byUse).slice(0, 8);
      list.replaceChildren(...shown.map((person) => h('li', {},
        h('button', { type: 'button', class: 'row click', onclick: () => { el.close(); recordPayment(person); } },
          who(person), badge(statusOf(person))))));
      if (!shown.length) list.append(h('li', { class: 'muted' }, 'No one found. If they are new, add them first.'));
    };
    const el = dialog('Who paid?', searchBox('Search by name, phone or email', '', draw), list,
      button('Add a new customer', () => { el.close(); addCustomer(); }, 'secondary wide'));
    draw('');
  }

  function fact(label, value) {
    return [h('dt', {}, label), h('dd', {}, value)];
  }

  function showPerson(person) {
    const bills = data.bills.filter((b) => b.owner_id === person.id);
    const status = statusOf(person);
    const el = dialog(person.name || 'No name',
      h('dl', {},
        fact('Plan', badge(status)),
        person.expires && status.kind !== 'free' && fact('Ends on', showDate(person.expires)),
        fact('Phone', person.mobile || 'Not given'),
        fact('Email', person.email || 'Not given'),
        person.business && fact('Business', person.business),
        fact('Joined', showDate(person.joined)),
        fact('Properties saved online', String(person.properties))),
      h('div', { class: 'actions' },
        button('Record payment', () => { el.close(); recordPayment(person); }),
        button('See usage', () => { el.close(); openUsage(person); }, 'secondary'),
        whatsappButton('WhatsApp', person.mobile, status.kind === 'ending' ? reminderMessage(person) : `${firstLine(person.name)}\n`)),
      h('h3', {}, 'Bills'),
      bills.length ? h('ul', { class: 'rows' }, bills.map(billRow)) : h('p', { class: 'muted' }, 'No bills yet.'));
  }

  // Easy to read out and type, and still too many to guess.
  function easyPassword() {
    const digits = Array.from(crypto.getRandomValues(new Uint32Array(8)), (n) => n % 10).join('');
    return `bhai${digits}`;
  }

  function addCustomer() {
    const field = (id, label, props) => {
      const input = h('input', { type: 'text', id, autocomplete: 'off', required: true, maxlength: '100', ...props });
      return { input, row: h('div', {}, h('label', { for: id }, label), input) };
    };
    const name = field('new-name', 'Full name');
    const mobile = field('new-mobile', 'WhatsApp number', { type: 'tel', inputmode: 'tel', maxlength: '20' });
    const email = field('new-email', 'Email (they sign in with this)', { type: 'email' });
    const business = field('new-business', 'Business or PG name (optional)', { required: false });
    const password = field('new-password', 'Password for them (you can change it)', {
      minlength: '8', maxlength: '72', autocapitalize: 'none', spellcheck: 'false', value: easyPassword(),
    });
    const error = h('p', { class: 'error', role: 'alert' });
    const submit = h('button', { type: 'submit', class: 'btn primary wide' }, 'Add customer');

    const el = dialog('Add a customer',
      h('form', {
        onsubmit: async (event) => {
          event.preventDefault();
          submit.disabled = true;
          submit.textContent = 'Adding...';
          error.textContent = '';
          const customer = {
            name: name.input.value.trim(), mobile: mobile.input.value.trim(), email: email.input.value.trim().toLowerCase(),
            business: business.input.value.trim(), password: password.input.value,
          };
          try {
            customer.id = (await api.addCustomer(customer)).id;
          } catch (e) {
            error.textContent = explain(e);
            submit.disabled = false;
            submit.textContent = 'Add customer';
            return;
          }
          el.close();
          // The account is made from here on, whatever happens to the refresh.
          try { await refresh(); } catch (e) { toast('Added, but the lists could not be updated. Reload the page.'); }
          showNewCustomer(customer);
        },
      }, name.row, mobile.row, email.row, business.row, password.row, error, submit));
  }

  // The only time the password is shown: it cannot be looked up later.
  function showNewCustomer(customer) {
    const person = data?.people.find((p) => p.id === customer.id);
    // Stays open under the payment form, so the password is still there to send.
    dialog(`${customer.name} is added`,
      h('dl', {},
        fact('Email', customer.email),
        fact('Password', customer.password),
        fact('Plan', person ? badge(statusOf(person)) : 'Free plan')),
      h('p', { class: 'result' }, 'Send these sign-in details now. The password cannot be seen again after you close this.'),
      h('div', { class: 'actions end' },
        person && button('Record payment', () => recordPayment(person), 'secondary'),
        whatsappButton('Send on WhatsApp', customer.mobile, signInMessage(customer))));
  }

  function radios(name, options, selected, onchange) {
    return h('div', { class: `options ${name}` }, options.map(({ value, label, note }) =>
      h('label', { class: 'option' },
        h('input', { type: 'radio', name, value, checked: value === selected, onchange: () => onchange(value) }),
        h('span', {}, h('strong', {}, label), note && h('span', {}, note)))));
  }

  function recordPayment(person, wantedYears = 1) {
    const id = crypto.randomUUID(); // The same payment sent twice still makes one bill.
    const today = isoDay(Date.now());
    let years = wantedYears;
    let method = 'UPI';
    const priceOf = (y) => data.plans.find((p) => p.years === y).price;

    const amount = h('input', { type: 'number', id: 'amount', min: '1', step: '0.01', inputmode: 'decimal', required: true, value: priceOf(years) });
    const paidOn = h('input', { type: 'date', id: 'paid-on', max: today, required: true, value: today });
    const reference = h('input', { type: 'text', id: 'reference', maxlength: '100', autocomplete: 'off' });
    const result = h('p', { class: 'result' });
    const error = h('p', { class: 'error', role: 'alert' });
    const submit = h('button', { type: 'submit', class: 'btn primary wide' }, 'Save payment and switch Premium on');
    const start = Math.max(new Date(person.next_start), Date.now());
    const drawResult = () => {
      const days = Math.round((start - Date.now()) / DAY);
      const extra = days > 0 ? ` This includes ${count(days, 'day', 'days')} left from their current plan.` : '';
      result.textContent = `Premium will be on until ${showDate(addYears(start, years))}.${extra}`;
    };
    drawResult();

    const el = dialog(`Payment from ${person.name || 'No name'}`,
      h('form', {
        onsubmit: async (event) => {
          event.preventDefault();
          submit.disabled = true;
          error.textContent = '';
          let bill;
          try {
            bill = await api.recordPayment({
              id, ownerId: person.id, years, amount: Number(amount.value), method,
              reference: reference.value,
              paidAt: paidOn.value === today ? new Date().toISOString() : `${paidOn.value}T12:00:00+05:30`,
            });
          } catch (e) {
            error.textContent = explain(e);
            submit.disabled = false;
            return;
          }
          el.close();
          // The payment is saved from here on, whatever happens to the refresh.
          try { await refresh(); } catch (e) { toast('Saved, but the lists could not be updated. Reload the page.'); }
          showBill(bill, true);
        },
      },
      h('p', { class: 'muted' }, [person.mobile, person.email].filter(Boolean).join(' · ')),
      h('fieldset', {}, h('legend', {}, 'Plan'),
        radios('plan', data.plans.map((p) => ({ value: p.years, label: yearsText(p.years), note: money(p.price) })), years, (v) => {
          years = v; amount.value = priceOf(v); drawResult();
        })),
      h('div', { class: 'pair' },
        h('div', {}, h('label', { for: 'amount' }, 'Amount received (₹)'), amount),
        h('div', {}, h('label', { for: 'paid-on' }, 'Paid on'), paidOn)),
      h('fieldset', {}, h('legend', {}, 'Paid by'),
        radios('method', METHODS.map((m) => ({ value: m, label: m })), method, (v) => { method = v; })),
      h('label', { for: 'reference' }, 'Payment reference (optional, shown on the bill)'), reference,
      result, error, submit));
  }

  function showBill(bill, isNew) {
    const cancelled = bill.status === 'cancelled';
    dialog(isNew ? 'Payment saved, Premium is on' : `Bill ${billNo(bill)}`,
      h('article', { class: 'bill' },
        h('div', { class: 'bill-head' },
          h('div', { class: 'brand' }, h('img', { src: 'logo.png', alt: '', width: 40, height: 45 }), 'Bhai App'),
          h('div', { class: 'bill-no' }, h('strong', {}, `Bill ${billNo(bill)}`), showDate(bill.paid_at))),
        cancelled && h('p', { class: 'stamp' }, `✕ Cancelled on ${showDate(bill.cancelled_at)}`),
        h('dl', {},
          fact('Billed to', bill.billed_name || 'No name'),
          bill.billed_mobile && fact('Phone', bill.billed_mobile),
          bill.billed_email && fact('Email', bill.billed_email),
          fact('Plan', `Bhai App Premium, ${yearsText(bill.duration_years)}`),
          fact('Premium', `${showDate(bill.plan_from)} to ${showDate(bill.plan_until)}`),
          fact('Paid by', bill.payment_method),
          bill.payment_reference && fact('Reference', bill.payment_reference)),
        h('div', { class: 'bill-total' }, h('span', {}, cancelled ? 'Amount' : 'Amount paid'), h('strong', {}, money(bill.amount_inr))),
        h('p', { class: 'muted' }, 'Questions? WhatsApp +91 96563 99452')),
      h('div', { class: 'actions' },
        !cancelled && whatsappButton('Send on WhatsApp', bill.billed_mobile, billMessage(bill)),
        button('Print or save as PDF', () => {
          const title = document.title;
          document.title = `Bhai App bill ${billNo(bill)}`; // Becomes the PDF's file name.
          window.print();
          document.title = title;
        }, 'secondary'),
        !cancelled && !isNew && button('Cancel this bill', () => confirmDialog(
          `Cancel bill ${billNo(bill)}?`,
          `${bill.billed_name} goes back to the plan they had before this payment. The bill stays in the list, marked cancelled. This cannot be undone.`,
          'Cancel the bill', () => api.cancelBill(bill.id), `Bill ${billNo(bill)} is cancelled.`), 'quiet danger-text')));
  }

  // ---------- Start ----------

  (async () => {
    if (await api.isSignedIn()) await refresh();
    else showSignIn();
  })();
  // Pick up new requests when coming back from WhatsApp.
  document.addEventListener('visibilitychange', () => {
    if (!document.hidden && data && !document.querySelector('dialog') && document.activeElement?.type !== 'search') {
      refresh().catch(() => {});
    }
  });
})();
