// The only file that talks to the server. The key below is the public one the app also
// ships with; what an account may see or do is decided by the database
// (supabase/migrations/20261225000000_payments_and_bills_panel.sql).
(() => {
  const client = supabase.createClient(
    'https://dsminsgahrnwzskmwsvn.supabase.co',
    'sb_publishable_Jf1BIZCrl_l2zP0xcD0OGQ_wxYu06Z2',
    // Signed out when the browser tab is closed.
    { auth: { storage: window.sessionStorage, detectSessionInUrl: false } },
  );

  async function call(name, args) {
    const { data, error } = await client.rpc(name, args);
    if (error) throw error;
    return data;
  }

  // supabase/functions/admin-add-customer: only the server can make accounts for others.
  async function addCustomer(customer) {
    const { data, error } = await client.functions.invoke('admin-add-customer', { body: customer });
    if (!error) return data;
    const answer = await error.context?.json?.().catch(() => null);
    if (error.context?.status === 401) throw new Error('not authenticated');
    throw new Error(answer?.error ||
      'We could not reach the server. Look for them in People before you try again.');
  }

  window.api = {
    isSignedIn: async () => (await client.auth.getSession()).data.session !== null,
    signIn: async (email, password) => {
      const { error } = await client.auth.signInWithPassword({ email, password });
      if (error) throw error;
    },
    signOut: () => client.auth.signOut({ scope: 'local' }),
    // Payments and bills must still open when only the usage numbers fail.
    load: async () => {
      const [panel, usage] = await Promise.all([
        call('admin_panel_data'),
        call('admin_usage_data').then((rows) => ({ usage: rows }), (usageError) => ({ usageError })),
      ]);
      return { ...panel, ...usage };
    },
    recordPayment: (p) => call('admin_record_payment', {
      p_id: p.id, p_owner_id: p.ownerId, p_years: p.years, p_amount: p.amount,
      p_method: p.method, p_reference: p.reference, p_paid_at: p.paidAt,
    }),
    addCustomer,
    cancelBill: (id) => call('admin_cancel_bill', { p_id: id }),
    closeRequest: (id) => call('admin_close_request', { p_id: id }),
  };
})();
