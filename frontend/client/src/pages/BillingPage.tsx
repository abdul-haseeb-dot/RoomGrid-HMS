import React, { useEffect, useState } from 'react';
import { api } from '../services/api';
import { InvoiceSummary, Payment } from '../types/hms';

export const BillingPage: React.FC = () => {
  const [invoices, setInvoices] = useState<InvoiceSummary[]>([]);
  const [payments, setPayments] = useState<Payment[]>([]);
  const [selectedInv, setSelectedInv] = useState<InvoiceSummary | null>(null);
  const [amount, setAmount] = useState('');
  const [method, setMethod] = useState<'Cash' | 'Credit Card' | 'Bank Transfer'>('Credit Card');
  const [referenceNo, setReferenceNo] = useState('');
  const [error, setError] = useState<string | null>(null);
  const [message, setMessage] = useState<string | null>(null);

  const loadData = async () => {
    const res = await api.getBilling();
    setInvoices(res.invoices);
    setPayments(res.payments);
  };

  useEffect(() => {
    loadData();
  }, []);

  const openPaymentModal = (inv: InvoiceSummary) => {
    setSelectedInv(inv);
    setAmount(String(inv.balance_due));
    // BR13: Bank discounts automatically lock payment method to Credit Card
    setMethod(inv.discount_source === 'Bank' ? 'Credit Card' : 'Cash');
    setReferenceNo('');
    setError(null);
    setMessage(null);
  };

  const handlePay = async (e: React.FormEvent) => {
    e.preventDefault();
    if (!selectedInv) return;
    setError(null);
    try {
      await api.recordPayment({
        invoice_id: selectedInv.invoice_id,
        amount: Number(amount),
        payment_method: method,
        reference_no: referenceNo || undefined,
      });
      setMessage(`Payment recorded on Invoice #${selectedInv.invoice_id}.`);
      setSelectedInv(null);
      await loadData();
    } catch (err) {
      setError((err as Error).message);
    }
  };

  return (
    <div className="space-y-6">
      {message && (
        <div className="p-3 rounded-md bg-emerald-50 border border-emerald-200 text-xs text-emerald-800">
          {message}
        </div>
      )}
      {error && (
        <div className="p-3 rounded-md bg-rose-50 border border-rose-200 text-xs text-rose-800">
          {error}
        </div>
      )}

      {selectedInv && (
        <form onSubmit={handlePay} className="bg-white border border-slate-300 rounded-lg p-5 space-y-3">
          <div className="flex items-center justify-between">
            <h3 className="text-sm font-semibold">
              Record Payment · Invoice #{selectedInv.invoice_id} ({selectedInv.guest_name})
            </h3>
            <button type="button" onClick={() => setSelectedInv(null)} className="text-xs text-slate-500">
              Close
            </button>
          </div>
          <div className="text-xs text-slate-500">
            Balance Due: <strong>PKR {Number(selectedInv.balance_due).toLocaleString()}</strong>
            {selectedInv.discount_source === 'Bank' && ' · Bank discount active (Credit Card required per BR13)'}
          </div>
          <div className="grid grid-cols-1 md:grid-cols-3 gap-3">
            <input
              type="number"
              step="0.01"
              max={selectedInv.balance_due}
              required
              value={amount}
              onChange={(e) => setAmount(e.target.value)}
              placeholder="Amount"
              className="text-sm border border-slate-200 rounded-md px-3 py-1.5"
            />
            <select
              value={method}
              disabled={selectedInv.discount_source === 'Bank'}
              onChange={(e) => setMethod(e.target.value as 'Cash' | 'Credit Card' | 'Bank Transfer')}
              className="text-sm border border-slate-200 rounded-md px-3 py-1.5 bg-white disabled:bg-slate-100"
            >
              <option value="Cash">Cash</option>
              <option value="Credit Card">Credit Card</option>
              <option value="Bank Transfer">Bank Transfer</option>
            </select>
            <input
              value={referenceNo}
              onChange={(e) => setReferenceNo(e.target.value)}
              placeholder="Reference # (optional)"
              className="text-sm border border-slate-200 rounded-md px-3 py-1.5"
            />
          </div>
          <button type="submit" className="px-4 py-2 rounded-md bg-slate-900 text-white text-sm font-medium">
            Submit Payment
          </button>
        </form>
      )}

      <div className="bg-white border border-slate-200 rounded-lg overflow-hidden">
        <div className="px-5 py-4 border-b border-slate-200">
          <h2 className="text-sm font-semibold text-slate-900">Invoices (v_invoice_summary — BR12)</h2>
        </div>
        <div className="overflow-x-auto">
          <table className="w-full text-sm text-left">
            <thead className="bg-slate-50 text-xs text-slate-500 border-b border-slate-200">
              <tr>
                <th className="px-4 py-2.5 font-medium">Invoice</th>
                <th className="px-4 py-2.5 font-medium">Guest</th>
                <th className="px-4 py-2.5 font-medium">Total</th>
                <th className="px-4 py-2.5 font-medium">Paid</th>
                <th className="px-4 py-2.5 font-medium">Balance</th>
                <th className="px-4 py-2.5 font-medium">Status</th>
                <th className="px-4 py-2.5 font-medium">Action</th>
              </tr>
            </thead>
            <tbody className="divide-y divide-slate-100">
              {invoices.map((inv) => (
                <tr key={inv.invoice_id} className="hover:bg-slate-50">
                  <td className="px-4 py-2.5 font-medium">#{inv.invoice_id}</td>
                  <td className="px-4 py-2.5">{inv.guest_name}</td>
                  <td className="px-4 py-2.5">PKR {Number(inv.total_amount).toLocaleString()}</td>
                  <td className="px-4 py-2.5 text-slate-600">PKR {Number(inv.amount_paid).toLocaleString()}</td>
                  <td className="px-4 py-2.5 font-medium">PKR {Number(inv.balance_due).toLocaleString()}</td>
                  <td className="px-4 py-2.5">
                    <span className="px-2 py-0.5 rounded-full text-xs border border-slate-200 bg-slate-50">
                      {inv.payment_status}
                    </span>
                  </td>
                  <td className="px-4 py-2.5">
                    {Number(inv.balance_due) > 0 && (
                      <button
                        onClick={() => openPaymentModal(inv)}
                        className="text-xs text-slate-900 font-medium underline"
                      >
                        Record Payment
                      </button>
                    )}
                  </td>
                </tr>
              ))}
            </tbody>
          </table>
        </div>
      </div>

      <div className="bg-white border border-slate-200 rounded-lg overflow-hidden">
        <div className="px-5 py-4 border-b border-slate-200">
          <h2 className="text-sm font-semibold text-slate-900">Recent Payments</h2>
        </div>
        <div className="overflow-x-auto">
          <table className="w-full text-sm text-left">
            <thead className="bg-slate-50 text-xs text-slate-500 border-b border-slate-200">
              <tr>
                <th className="px-4 py-2.5 font-medium">ID</th>
                <th className="px-4 py-2.5 font-medium">Invoice</th>
                <th className="px-4 py-2.5 font-medium">Amount</th>
                <th className="px-4 py-2.5 font-medium">Method</th>
                <th className="px-4 py-2.5 font-medium">Reference</th>
              </tr>
            </thead>
            <tbody className="divide-y divide-slate-100">
              {payments.map((p) => (
                <tr key={p.payment_id} className="hover:bg-slate-50">
                  <td className="px-4 py-2.5">#{p.payment_id}</td>
                  <td className="px-4 py-2.5">#{p.invoice_id}</td>
                  <td className="px-4 py-2.5 font-medium">PKR {Number(p.amount).toLocaleString()}</td>
                  <td className="px-4 py-2.5 text-slate-600">{p.payment_method}</td>
                  <td className="px-4 py-2.5 font-mono text-xs text-slate-500">{p.reference_no || '—'}</td>
                </tr>
              ))}
            </tbody>
          </table>
        </div>
      </div>
    </div>
  );
};
