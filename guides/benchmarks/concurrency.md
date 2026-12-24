# Concurrent callers

Shows what happens when several processes extract text at the same time. Every run does the
same work: it reads one full page of the book (17 pages, 4 MB) 8 times. The input says how many
processes share those 8 calls. The time is for all 8 calls, not for one.

The calls take one of three routes:

- **one server**: every caller uses the same `PdfExtractor` server, which takes one call at a time.
- **one server per caller**: each caller has its own server, started with
  `PdfExtractor.start_link(name: ...)`.
- **no server**: each caller uses the library's internal module to run the Python code
  directly. Compare this with "one server" to see what going through the server adds.

Compare the median for the same route across caller counts to see if splitting the work
saves time. Within each table, compare "one server" with "one server per caller" to see if
a pool helps. All servers in the same BEAM share one Python interpreter. Its lock lets
only one thread run Python code at a time.

Each call to a shared server waits for the calls ahead of it. That wait counts towards
its `:timeout` (5 seconds by default). Allow more time if many processes share a server.
The suite measures how long the batch takes. It does not show how long a short call waits
behind a long one.

**Use one server for all rendering.** This suite measures text extraction. Rendering uses
PDFium, which is not thread-safe. Until the library locks access to PDFium, send all render
calls to the same server.

These numbers come from one machine at one point in time. The end of the page says
[how they were measured](#how-this-was-measured), and the [overview](overview.md) explains how to
read them. The [full HTML report](benchmarks/concurrency/index.html) has a page with more graphs for
every scenario.

## Results



### 1 caller

<table>
  <tr>
    <th>Name</th>
    <th style="text-align: right">IPS</th>
    <th style="text-align: right">Average</th>
    <th style="text-align: right">Deviation</th>
    <th style="text-align: right">Median</th>
    <th style="text-align: right">99th&nbsp;%</th>
    <th style="text-align: right">Samples</th>
  </tr>

  <tr>
    <td style="white-space: nowrap">one server</td>
    <td style="white-space: nowrap; text-align: right">1.76</td>
    <td style="white-space: nowrap; text-align: right">566.60 ms</td>
    <td style="white-space: nowrap; text-align: right">&plusmn;9.49%</td>
    <td style="white-space: nowrap; text-align: right">554.36 ms</td>
    <td style="white-space: nowrap; text-align: right">686.38 ms</td>
    <td style="white-space: nowrap; text-align: right">18</td>
  </tr>

  <tr>
    <td style="white-space: nowrap">one server per caller</td>
    <td style="white-space: nowrap; text-align: right">1.72</td>
    <td style="white-space: nowrap; text-align: right">583.03 ms</td>
    <td style="white-space: nowrap; text-align: right">&plusmn;6.21%</td>
    <td style="white-space: nowrap; text-align: right">587.84 ms</td>
    <td style="white-space: nowrap; text-align: right">641.19 ms</td>
    <td style="white-space: nowrap; text-align: right">18</td>
  </tr>

  <tr>
    <td style="white-space: nowrap">no server</td>
    <td style="white-space: nowrap; text-align: right">1.65</td>
    <td style="white-space: nowrap; text-align: right">607.45 ms</td>
    <td style="white-space: nowrap; text-align: right">&plusmn;6.69%</td>
    <td style="white-space: nowrap; text-align: right">615.24 ms</td>
    <td style="white-space: nowrap; text-align: right">691.59 ms</td>
    <td style="white-space: nowrap; text-align: right">17</td>
  </tr>

</table>

Compared with the fastest:

<table>
  <tr>
    <th>Name</th>
    <th style="text-align: right">IPS</th>
    <th style="text-align: right">Slower</th>
  </tr>
  <tr>
    <td style="white-space: nowrap">one server</td>
    <td style="white-space: nowrap;text-align: right">1.76</td>
    <td>&nbsp;</td>
  </tr>

  <tr>
    <td style="white-space: nowrap">one server per caller</td>
    <td style="white-space: nowrap; text-align: right">1.72</td>
    <td style="white-space: nowrap; text-align: right">1.03x</td>
  </tr>

  <tr>
    <td style="white-space: nowrap">no server</td>
    <td style="white-space: nowrap; text-align: right">1.65</td>
    <td style="white-space: nowrap; text-align: right">1.07x</td>
  </tr>

</table>


<iframe src="benchmarks/concurrency/index_1_caller_comparison.html" title="Graphs for 1 caller" loading="lazy" style="width: 100%; height: 960px; border: 1px solid #ccc; background: white"></iframe>

[Open these graphs on their own page](benchmarks/concurrency/index_1_caller_comparison.html)


### 2 callers

<table>
  <tr>
    <th>Name</th>
    <th style="text-align: right">IPS</th>
    <th style="text-align: right">Average</th>
    <th style="text-align: right">Deviation</th>
    <th style="text-align: right">Median</th>
    <th style="text-align: right">99th&nbsp;%</th>
    <th style="text-align: right">Samples</th>
  </tr>

  <tr>
    <td style="white-space: nowrap">one server</td>
    <td style="white-space: nowrap; text-align: right">1.69</td>
    <td style="white-space: nowrap; text-align: right">591.68 ms</td>
    <td style="white-space: nowrap; text-align: right">&plusmn;7.98%</td>
    <td style="white-space: nowrap; text-align: right">601.53 ms</td>
    <td style="white-space: nowrap; text-align: right">705.85 ms</td>
    <td style="white-space: nowrap; text-align: right">17</td>
  </tr>

  <tr>
    <td style="white-space: nowrap">one server per caller</td>
    <td style="white-space: nowrap; text-align: right">1.53</td>
    <td style="white-space: nowrap; text-align: right">653.01 ms</td>
    <td style="white-space: nowrap; text-align: right">&plusmn;13.00%</td>
    <td style="white-space: nowrap; text-align: right">630.55 ms</td>
    <td style="white-space: nowrap; text-align: right">803.13 ms</td>
    <td style="white-space: nowrap; text-align: right">16</td>
  </tr>

  <tr>
    <td style="white-space: nowrap">no server</td>
    <td style="white-space: nowrap; text-align: right">1.49</td>
    <td style="white-space: nowrap; text-align: right">669.75 ms</td>
    <td style="white-space: nowrap; text-align: right">&plusmn;7.85%</td>
    <td style="white-space: nowrap; text-align: right">664.95 ms</td>
    <td style="white-space: nowrap; text-align: right">767.87 ms</td>
    <td style="white-space: nowrap; text-align: right">16</td>
  </tr>

</table>

Compared with the fastest:

<table>
  <tr>
    <th>Name</th>
    <th style="text-align: right">IPS</th>
    <th style="text-align: right">Slower</th>
  </tr>
  <tr>
    <td style="white-space: nowrap">one server</td>
    <td style="white-space: nowrap;text-align: right">1.69</td>
    <td>&nbsp;</td>
  </tr>

  <tr>
    <td style="white-space: nowrap">one server per caller</td>
    <td style="white-space: nowrap; text-align: right">1.53</td>
    <td style="white-space: nowrap; text-align: right">1.1x</td>
  </tr>

  <tr>
    <td style="white-space: nowrap">no server</td>
    <td style="white-space: nowrap; text-align: right">1.49</td>
    <td style="white-space: nowrap; text-align: right">1.13x</td>
  </tr>

</table>


<iframe src="benchmarks/concurrency/index_2_callers_comparison.html" title="Graphs for 2 callers" loading="lazy" style="width: 100%; height: 960px; border: 1px solid #ccc; background: white"></iframe>

[Open these graphs on their own page](benchmarks/concurrency/index_2_callers_comparison.html)


### 4 callers

<table>
  <tr>
    <th>Name</th>
    <th style="text-align: right">IPS</th>
    <th style="text-align: right">Average</th>
    <th style="text-align: right">Deviation</th>
    <th style="text-align: right">Median</th>
    <th style="text-align: right">99th&nbsp;%</th>
    <th style="text-align: right">Samples</th>
  </tr>

  <tr>
    <td style="white-space: nowrap">one server</td>
    <td style="white-space: nowrap; text-align: right">1.72</td>
    <td style="white-space: nowrap; text-align: right">582.56 ms</td>
    <td style="white-space: nowrap; text-align: right">&plusmn;5.57%</td>
    <td style="white-space: nowrap; text-align: right">592.80 ms</td>
    <td style="white-space: nowrap; text-align: right">630.95 ms</td>
    <td style="white-space: nowrap; text-align: right">18</td>
  </tr>

  <tr>
    <td style="white-space: nowrap">one server per caller</td>
    <td style="white-space: nowrap; text-align: right">1.60</td>
    <td style="white-space: nowrap; text-align: right">625.52 ms</td>
    <td style="white-space: nowrap; text-align: right">&plusmn;7.87%</td>
    <td style="white-space: nowrap; text-align: right">649.01 ms</td>
    <td style="white-space: nowrap; text-align: right">693.17 ms</td>
    <td style="white-space: nowrap; text-align: right">16</td>
  </tr>

  <tr>
    <td style="white-space: nowrap">no server</td>
    <td style="white-space: nowrap; text-align: right">1.45</td>
    <td style="white-space: nowrap; text-align: right">691.20 ms</td>
    <td style="white-space: nowrap; text-align: right">&plusmn;7.26%</td>
    <td style="white-space: nowrap; text-align: right">707.71 ms</td>
    <td style="white-space: nowrap; text-align: right">763.85 ms</td>
    <td style="white-space: nowrap; text-align: right">15</td>
  </tr>

</table>

Compared with the fastest:

<table>
  <tr>
    <th>Name</th>
    <th style="text-align: right">IPS</th>
    <th style="text-align: right">Slower</th>
  </tr>
  <tr>
    <td style="white-space: nowrap">one server</td>
    <td style="white-space: nowrap;text-align: right">1.72</td>
    <td>&nbsp;</td>
  </tr>

  <tr>
    <td style="white-space: nowrap">one server per caller</td>
    <td style="white-space: nowrap; text-align: right">1.60</td>
    <td style="white-space: nowrap; text-align: right">1.07x</td>
  </tr>

  <tr>
    <td style="white-space: nowrap">no server</td>
    <td style="white-space: nowrap; text-align: right">1.45</td>
    <td style="white-space: nowrap; text-align: right">1.19x</td>
  </tr>

</table>


<iframe src="benchmarks/concurrency/index_4_callers_comparison.html" title="Graphs for 4 callers" loading="lazy" style="width: 100%; height: 960px; border: 1px solid #ccc; background: white"></iframe>

[Open these graphs on their own page](benchmarks/concurrency/index_4_callers_comparison.html)


### 8 callers

<table>
  <tr>
    <th>Name</th>
    <th style="text-align: right">IPS</th>
    <th style="text-align: right">Average</th>
    <th style="text-align: right">Deviation</th>
    <th style="text-align: right">Median</th>
    <th style="text-align: right">99th&nbsp;%</th>
    <th style="text-align: right">Samples</th>
  </tr>

  <tr>
    <td style="white-space: nowrap">one server</td>
    <td style="white-space: nowrap; text-align: right">1.73</td>
    <td style="white-space: nowrap; text-align: right">577.97 ms</td>
    <td style="white-space: nowrap; text-align: right">&plusmn;6.68%</td>
    <td style="white-space: nowrap; text-align: right">588.57 ms</td>
    <td style="white-space: nowrap; text-align: right">640.96 ms</td>
    <td style="white-space: nowrap; text-align: right">18</td>
  </tr>

  <tr>
    <td style="white-space: nowrap">one server per caller</td>
    <td style="white-space: nowrap; text-align: right">1.55</td>
    <td style="white-space: nowrap; text-align: right">646.72 ms</td>
    <td style="white-space: nowrap; text-align: right">&plusmn;10.51%</td>
    <td style="white-space: nowrap; text-align: right">644.35 ms</td>
    <td style="white-space: nowrap; text-align: right">819.56 ms</td>
    <td style="white-space: nowrap; text-align: right">16</td>
  </tr>

  <tr>
    <td style="white-space: nowrap">no server</td>
    <td style="white-space: nowrap; text-align: right">1.46</td>
    <td style="white-space: nowrap; text-align: right">684.84 ms</td>
    <td style="white-space: nowrap; text-align: right">&plusmn;9.59%</td>
    <td style="white-space: nowrap; text-align: right">680.94 ms</td>
    <td style="white-space: nowrap; text-align: right">810.59 ms</td>
    <td style="white-space: nowrap; text-align: right">15</td>
  </tr>

</table>

Compared with the fastest:

<table>
  <tr>
    <th>Name</th>
    <th style="text-align: right">IPS</th>
    <th style="text-align: right">Slower</th>
  </tr>
  <tr>
    <td style="white-space: nowrap">one server</td>
    <td style="white-space: nowrap;text-align: right">1.73</td>
    <td>&nbsp;</td>
  </tr>

  <tr>
    <td style="white-space: nowrap">one server per caller</td>
    <td style="white-space: nowrap; text-align: right">1.55</td>
    <td style="white-space: nowrap; text-align: right">1.12x</td>
  </tr>

  <tr>
    <td style="white-space: nowrap">no server</td>
    <td style="white-space: nowrap; text-align: right">1.46</td>
    <td style="white-space: nowrap; text-align: right">1.18x</td>
  </tr>

</table>


<iframe src="benchmarks/concurrency/index_8_callers_comparison.html" title="Graphs for 8 callers" loading="lazy" style="width: 100%; height: 960px; border: 1px solid #ccc; background: white"></iframe>

[Open these graphs on their own page](benchmarks/concurrency/index_8_callers_comparison.html)



## How this was measured

| | |
| --- | --- |
| Date | 2026-12-24 03:17 UTC |
| Commit | f7d59b7 |
| Machine | AMD Ryzen 5 3600X 6-Core Processor, 8 cores, 23.47 GB memory |
| System | Linux 6.18.66 |
| Elixir | 1.20.5 on Erlang/OTP 29.2 |
| Python | 3.15.3 |
| pdfplumber | 0.11.11 |
| Mode | full |
| Run times | 1 s of warmup and 10 s of measurement per scenario, 2 min 20 s in total |
| Load | 5.17 at the start and 4.77 at the end (1-minute average) |