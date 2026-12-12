'use strict';
'require view';
'require rpc';
'require poll';
'require ui';

const object = 'openconnect-totp';
const list = rpc.declare({ object, method: 'interfaces', expect: { interfaces: [] }, reject: true });
const actions = {};
for (const method of ['connect', 'disconnect', 'submit'])
	actions[method] = rpc.declare({ object, method, reject: true,
		params: method === 'submit' ? ['iface', 'request', 'code'] : ['iface'] });

const errors = {
	interface: _('The interface was removed or its protocol changed.'),
	config: _('Check the manual token settings for this interface.'),
	pending: _('Apply or discard pending network changes before connecting.'),
	reload: _('The settings were saved, but netifd could not reload them.'),
	network: _('The network request failed.'),
	expired: _('This code request has expired. Check the connection status.'),
	code: _('Enter 6 to 8 digits.')
};

const states = {
	up: _('Connected'), down: _('Disconnected'), pending: _('Connecting…'),
	protocol: _('Restart the network service to load OpenConnect.'),
	unknown: _('Status unavailable')
};

return view.extend({
	load: list,
	render(interfaces) {
		const rows = new Map();
		const writable = L.hasViewPermission();
		const table = E('table', { 'class': 'table' }, E('tr', { 'class': 'tr table-titles' },
			[_('Profile'), _('Status'), ''].map(title => E('th', { 'class': 'th' }, title))));
		const empty = E('p', {}, [_('Create an OpenConnect interface.'), ' ',
			E('a', { href: L.url('admin/network/network') }, _('Network → Interfaces'))]);
		const section = E('div', { 'class': 'cbi-section' }, [table, empty]);
		let waitingFor = null;
		let dialog = null;
		let generation = 0;

		async function refresh() {
			const current = ++generation;
			const items = await list();
			if (generation === current) update(items);
		}

		function closeDialog() {
			if (!dialog) return;
			dialog.input.value = '';
			if (dialog.input.isConnected) ui.hideModal();
			dialog.trigger.focus();
			dialog = null;
		}

		function showCode(item, trigger) {
			const input = E('input', { id: 'oc-totp', type: 'password', inputmode: 'numeric',
				autocomplete: 'one-time-code', required: '', pattern: '[0-9]{6,8}', maxlength: 8,
				title: errors.code });
			const send = E('button', { type: 'submit', 'class': 'btn cbi-button cbi-button-positive' }, _('Send code'));
			const form = E('form', {}, [
				E('label', { for: input.id }, _('Code from your authenticator app')),
				input,
				E('div', { 'class': 'right' }, [
					E('button', { type: 'button', 'class': 'btn', click: closeDialog }, _('Close')),
					send
				])
			]);
			form.onsubmit = async ev => {
				ev.preventDefault();
				if (send.disabled || dialog?.input !== input) return;
				send.disabled = true;
				try {
					const reply = actions.submit(item.name, item.request, input.value);
					input.value = '';
					const result = await reply;
					if (!result.ok) throw new Error(errors[result.error] || _('RPC error'));
					if (dialog?.input === input) closeDialog();
				} catch (err) {
					ui.addNotification(null, E('p', String(err)));
				} finally {
					send.disabled = false;
				}
				await refresh();
			};
			waitingFor = null;
			dialog = { item, input, trigger };
			ui.showModal(_('One-time code · %s').format(item.name), [form], 'oc-totp-dialog');
			input.focus();
		}

		function actionButton(item, method, label) {
			const btn = E('button', { type: 'button',
				'class': 'btn cbi-button' + (method === 'disconnect' ? '' : ' cbi-button-action') }, label);
			btn.disabled = !writable;
			btn.onclick = async () => {
				if (method === 'code') return showCode(item, btn);
				waitingFor = method === 'connect' ? item.name : null;
				btn.disabled = true;
				try {
					const result = await actions[method](item.name);
					if (!result.ok) throw new Error(errors[result.error] || _('RPC error'));
				} catch (err) {
					if (waitingFor === item.name) waitingFor = null;
					ui.addNotification(null, E('p', String(err)));
				} finally {
					btn.disabled = !writable;
				}
				await refresh();
			};
			return btn;
		}

		function update(items) {
			if (dialog && !items.some(i => i.name === dialog.item.name && i.request === dialog.item.request))
				closeDialog();
			for (const [name, row] of rows)
				if (!items.some(i => i.name === name)) {
					row.remove();
					rows.delete(name);
					if (waitingFor === name) waitingFor = null;
				}
			for (const item of items) {
				let row = rows.get(item.name);
				if (!row) {
					row = E('tr', { 'class': 'tr' });
					table.appendChild(row);
					rows.set(item.name, row);
				}
				const key = JSON.stringify(item);
				if (row.dataset.state !== key) {
					row.dataset.state = key;
					const controls = E('td', { 'class': 'td cbi-section-actions' });
					const buttons = E('div');
					controls.appendChild(buttons);
					if (item.request) {
						buttons.appendChild(actionButton(item, 'code', _('Enter code')));
						buttons.appendChild(actionButton(item, 'disconnect', _('Cancel')));
					} else if (item.state === 'down') {
						buttons.appendChild(actionButton(item, 'connect', _('Connect')));
					} else if (item.state === 'up' || item.state === 'pending') {
						buttons.appendChild(actionButton(item, 'disconnect', _('Disconnect')));
					}
					row.replaceChildren(E('td', { 'class': 'td' }, E('strong', {}, item.name)),
						E('td', { 'class': 'td' }, item.request ? _('Waiting for code') : states[item.state]), controls);
				}
				if (item.request && waitingFor === item.name && !document.body.classList.contains('modal-overlay-active'))
					showCode(item, row.querySelector('button'));
			}
			table.hidden = !items.length;
			empty.hidden = !!items.length;
		}
		update(interfaces);
		poll.add(refresh, 2);
		return E('div', {}, [
			E('link', { rel: 'stylesheet', href: L.resource('view/openconnect-totp.css') }),
			E('h2', {}, 'OpenConnect TOTP'), section
		]);
	},
	handleSave: null,
	handleSaveApply: null,
	handleReset: null
});
